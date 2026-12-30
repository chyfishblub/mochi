import AppKit
import SwiftUI

enum Source: Int {
    case claude, chrome, grok, duet
    var name: String { ["Claude", "Chrome", "Grok", "Claude Duet"][rawValue] }
}

/// What happened. Decides the icon on the bubble and how Mochi acts.
enum Kind: Int {
    case waiting, finished, failed, tab
}

/// Where a click on the bubble takes the user.
enum Target: Equatable {
    case app(bundleID: String)
    case appPath(String)
    case url(URL)
    case chromeTab(String)
    case none
}

struct AttentionItem: Identifiable, Equatable {
    let id = UUID()
    var source: Source
    var kind: Kind = .waiting
    var title: String
    var detail: String
    var target: Target
    var arrivedAt = Date()
    var snoozedUntil: Date?
    var lastNagAt: Date?
    /// Alerts with the same key replace each other (one bubble per Claude session).
    var key: String?
    /// Arrived while the user was already in that app: count it, but do not pop open or nag.
    var quiet = false
    /// The website a Chrome alert came from, so it can be ignored.
    var site: String?
}

struct IslandMetrics: Equatable {
    var menuBarHeight: CGFloat = 32
    var notchWidth: CGFloat = 0
    var hasNotch = false

    static func from(_ screen: NSScreen) -> IslandMetrics {
        let top = screen.safeAreaInsets.top
        if top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            return IslandMetrics(
                menuBarHeight: top,
                notchWidth: screen.frame.width - left.width - right.width,
                hasNotch: true
            )
        }
        let bar = screen.frame.maxY - screen.visibleFrame.maxY
        return IslandMetrics(menuBarHeight: bar > 5 ? bar : 25, notchWidth: 0, hasNotch: false)
    }
}

enum TestAlert {
    case claudeWaiting, claudeFinished, claudeError, chromeTab, grokReply, duetMessage
}

@MainActor
final class MochiModel: ObservableObject {
    @Published var items: [AttentionItem] = []
    @Published var hovered = false
    @Published var presenting = false
    @Published var nagging = false
    @Published var metrics = IslandMetrics()
    /// The bubble under the mouse. Kept here because @State needs Xcode's macro plugin.
    @Published var hoveredItem: UUID?

    /// Seconds an item can wait before Mochi starts nagging, and between nags after that.
    var nagDelay: TimeInterval = 180
    var nagRepeat: TimeInterval = 300

    private var presentUntil = Date.distantPast
    private var insideSince: Date?
    private var lastInside = Date.distantPast

    static let wing: CGFloat = 44
    static let rowHeight: CGFloat = 54
    static let rowSpacing: CGFloat = 9
    /// Black frame around the meadow, and the space between the meadow's edge and the bubbles.
    static let frame: CGFloat = 6
    static let padding: CGFloat = 14
    /// Mochi stands about this tall, so the meadow is never shorter.
    static let minContent: CGFloat = 92
    static let maxRows = 4

    var visibleItems: [AttentionItem] { items.filter { $0.snoozedUntil == nil } }
    var expanded: Bool { hovered || presenting || typing }
    /// True once anything has been ignored long enough to be nagged about.
    var restless: Bool { visibleItems.contains { $0.lastNagAt != nil } }

    // MARK: Today's list

    @Published private(set) var tasks: [DayTask] = []
    @Published var hoveredTask: UUID?
    /// The add-a-task field is open and has the keyboard.
    @Published var typing = false { didSet { if typing != oldValue { onTyping(typing) } } }
    @Published var draft = ""
    /// Set when the field is changing an existing task rather than adding one.
    private var editingTask: UUID?
    /// Lends the keyboard to the panel and gives it back. Set by AppDelegate.
    var onTyping: (Bool) -> Void = { _ in }
    /// Nil until loaded, so previews never touch the user's own list.
    private var tasksFile: URL?
    private var day = Calendar.current.startOfDay(for: Date())

    /// Unfinished first, finished at the bottom.
    var orderedTasks: [DayTask] { tasks.filter { $0.doneAt == nil } + tasks.filter { $0.doneAt != nil } }
    var openTasks: Int { tasks.filter { $0.doneAt == nil }.count }
    /// Only when the user looks: an alert popping out does not bring the list with it.
    var showsTasks: Bool { hovered || typing }

    func loadTasks(from file: URL, now: Date = Date()) {
        tasksFile = file
        tasks = TaskFile.load(file).rolledOver(to: now)
    }

    func setTasks(_ new: [DayTask]) {
        tasks = new
        if let tasksFile { TaskFile.save(new, to: tasksFile) }
    }

    func submitDraft() {
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { cancelDraft(); return }
        if let id = editingTask {
            setTasks(tasks.map { var t = $0; if t.id == id { t.title = title }; return t })
            cancelDraft()
        } else {
            setTasks(tasks + [DayTask(title: title)])
            draft = ""
        }
    }

    func cancelDraft() {
        draft = ""
        editingTask = nil
        typing = false
    }

    /// The user clicked into another app. Half-typed new tasks are kept, half-made edits are not.
    func leaveField() {
        if editingTask != nil { cancelDraft() } else { typing = false }
    }

    func edit(_ task: DayTask) {
        editingTask = task.id
        draft = task.title
        typing = true
    }

    func toggle(_ task: DayTask) {
        let finishing = task.doneAt == nil
        setTasks(tasks.map { var t = $0; if t.id == task.id { t.doneAt = finishing ? Date() : nil }; return t })
        if finishing { react(openTasks == 0 ? .done : .happy, for: openTasks == 0 ? 2.5 : 1.2) }
    }

    func moveToTop(_ task: DayTask) { setTasks([task] + tasks.filter { $0.id != task.id }) }

    func remove(_ task: DayTask) {
        if editingTask == task.id { cancelDraft() }
        setTasks(tasks.filter { $0.id != task.id })
    }

    private func startNewDayIfNeeded(_ now: Date) {
        let today = Calendar.current.startOfDay(for: now)
        guard today != day else { return }
        day = today
        setTasks(tasks.rolledOver(to: now))
    }

    // MARK: Connections

    /// Whether macOS lets Mochi see Chrome's tabs.
    @Published var chrome = Permission.unknown
    /// Websites the user told Mochi to stop mentioning.
    @Published private(set) var ignoredSites: [String] = UserDefaults.standard.stringArray(forKey: "ignoredSites") ?? []
    /// Brings a Chrome tab to the front. Set by Watchers.
    var showChromeTab: (String) -> Void = { _ in }

    func ignore(site: String) {
        if !ignoredSites.contains(site) { ignoredSites.append(site) }
        items.removeAll { $0.site == site }
        UserDefaults.standard.set(ignoredSites, forKey: "ignoredSites")
    }

    func unignore(site: String) {
        ignoredSites.removeAll { $0 == site }
        UserDefaults.standard.set(ignoredSites, forKey: "ignoredSites")
    }

    // MARK: Geometry

    var collapsedSize: CGSize {
        let gap = metrics.hasNotch ? metrics.notchWidth : 6
        return CGSize(width: gap + MochiModel.wing * 2, height: metrics.menuBarHeight)
    }

    private var tasksHeight: CGFloat { showsTasks ? TodayCard.height(tasks: tasks.count) + MochiModel.frame : 0 }

    var expandedSize: CGSize {
        let count = visibleItems.count
        let rows = CGFloat(max(1, min(count, MochiModel.maxRows)))
        var content = rows * MochiModel.rowHeight + (rows - 1) * MochiModel.rowSpacing
        if count > MochiModel.maxRows { content += 22 }
        content = max(content, MochiModel.minContent)
        let width = max(460, collapsedSize.width + 150)
        return CGSize(width: width, height: metrics.menuBarHeight + content + MochiModel.padding * 2 + MochiModel.frame + tasksHeight)
    }

    var islandSize: CGSize { expanded ? expandedSize : collapsedSize }

    // MARK: What Mochi is doing

    /// The face in the closed notch. Published only when it changes, so an idle Mochi costs almost nothing.
    @Published private(set) var face: Face = .open

    /// A short reaction (a happy hop, a nap) that briefly overrides the usual pose.
    @Published private var reaction: Pose?
    private var reactionUntil = Date.distantPast

    var pose: Pose {
        if let reaction { return reaction }
        if nagging { return .flap }
        guard let item = visibleItems.first(where: { $0.id == hoveredItem }) ?? visibleItems.first else {
            return openTasks > 0 ? .idle : .bath
        }
        switch item.kind {
        case .waiting: return .deliver
        case .finished: return .done
        case .failed: return .worry
        case .tab: return .alert
        }
    }

    private func react(_ pose: Pose, for seconds: TimeInterval) {
        reaction = pose
        reactionUntil = Date().addingTimeInterval(seconds)
        present(for: seconds)
    }

    // MARK: Items

    func add(_ item: AttentionItem) {
        items.insert(item, at: 0)
        present(for: 6)
    }

    /// An alert from outside (the inbox). Replaces any earlier alert with the same key.
    func receive(_ item: AttentionItem) {
        if let key = item.key { items.removeAll { $0.key == key } }
        if item.quiet { items.insert(item, at: 0) } else { add(item) }
    }

    /// An unread count that went up. One already listed just gets the new text, so a busy chat
    /// does not keep popping open, and a snoozed one stays snoozed.
    func update(_ item: AttentionItem) {
        if let i = items.firstIndex(where: { $0.key == item.key }) {
            items[i].title = item.title
            items[i].detail = item.detail
        } else {
            receive(item)
        }
    }

    func clear(key: String) {
        if items.contains(where: { $0.key == key }) { items.removeAll { $0.key == key } }
    }

    func clear(prefix: String) {
        if items.contains(where: { $0.key?.hasPrefix(prefix) == true }) {
            items.removeAll { $0.key?.hasPrefix(prefix) == true }
        }
    }

    func open(_ item: AttentionItem) {
        switch item.target {
        case .app(let bundleID):
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                NSWorkspace.shared.openApplication(at: url, configuration: .init())
            }
        case .appPath(let path):
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init())
        case .url(let url):
            NSWorkspace.shared.open(url)
        case .chromeTab(let id):
            showChromeTab(id)
        case .none:
            break
        }
        dismiss(item)
        react(.happy, for: 1.4)
    }

    func dismiss(_ item: AttentionItem) {
        items.removeAll { $0.id == item.id }
    }

    func snooze(_ item: AttentionItem, minutes: Double) {
        guard let i = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[i].snoozedUntil = Date().addingTimeInterval(minutes * 60)
        react(.sleep, for: 1.8)
    }

    func addTest(_ kind: TestAlert) {
        let claude = Target.app(bundleID: "com.anthropic.claudefordesktop")
        switch kind {
        case .claudeWaiting:
            add(AttentionItem(source: .claude, title: "Claude needs your answer", detail: "Landing page session", target: claude))
        case .claudeFinished:
            add(AttentionItem(source: .claude, kind: .finished, title: "Claude finished a task", detail: "Brand book session", target: claude))
        case .claudeError:
            add(AttentionItem(source: .claude, kind: .failed, title: "Claude hit a problem", detail: "Fitness tracker session", target: claude))
        case .chromeTab:
            add(AttentionItem(source: .chrome, kind: .tab, title: "A Chrome tab wants you", detail: "Linear · 3 unread", target: .app(bundleID: "com.google.Chrome")))
        case .grokReply:
            add(AttentionItem(source: .grok, kind: .finished, title: "Grok finished replying", detail: "New answer", target: .appPath("/Applications/Grok Bot.app")))
        case .duetMessage:
            add(AttentionItem(source: .duet, kind: .tab, title: "Claude Duet has something new", detail: "1 unread", target: .url(URL(string: "https://claude.ai/duet")!)))
        }
    }

    // MARK: Timing

    func present(for seconds: TimeInterval) {
        presentUntil = max(presentUntil, Date().addingTimeInterval(seconds))
        if !presenting { presenting = true }
    }

    /// Hover needs a short dwell so passing the mouse over the notch does not open the island,
    /// and a short grace so it does not snap shut the moment the mouse slips off.
    func pointer(inside: Bool, now: Date) {
        if inside {
            lastInside = now
            if insideSince == nil { insideSince = now }
        } else {
            insideSince = nil
        }
        let dwelled = insideSince.map { now.timeIntervalSince($0) >= 0.15 } ?? false
        let shouldHover = hovered ? now.timeIntervalSince(lastInside) < 0.4 : dwelled
        if hovered != shouldHover { hovered = shouldHover }
    }

    func tick(now: Date) {
        startNewDayIfNeeded(now)

        // Snoozed items come back as if they just arrived.
        for i in items.indices {
            if let until = items[i].snoozedUntil, until <= now {
                items[i].snoozedUntil = nil
                items[i].arrivedAt = now
                items[i].lastNagAt = nil
                present(for: 6)
            }
        }

        // Nag about anything that has waited too long.
        var shouldNag = false
        for i in items.indices where items[i].snoozedUntil == nil && !items[i].quiet {
            let since = items[i].lastNagAt ?? items[i].arrivedAt
            let limit = items[i].lastNagAt == nil ? nagDelay : nagRepeat
            if now.timeIntervalSince(since) >= limit {
                items[i].lastNagAt = now
                shouldNag = true
            }
        }
        if shouldNag {
            if !nagging { nagging = true }
            present(for: 8)
            Quack.play()
        }

        if reaction != nil, now >= reactionUntil { reaction = nil }

        let nextFace = Face.at(now, waiting: !visibleItems.isEmpty, restless: restless)
        if face != nextFace { face = nextFace }

        let stillPresenting = now < presentUntil
        if presenting != stillPresenting { presenting = stillPresenting }
        if !stillPresenting, nagging { nagging = false }
    }
}
