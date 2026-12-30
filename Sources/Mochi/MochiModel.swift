import AppKit
import SwiftUI

enum Source: Int {
    case claude, chrome, grok, duet, calendar
    var name: String { ["Claude", "Chrome", "Grok", "Claude Duet", "Calendar"][rawValue] }
}

/// What happened. Decides the icon on the bubble and how Mochi acts.
enum Kind: Int {
    case waiting, finished, failed, tab, event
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
    case claudeWaiting, claudeFinished, claudeError, chromeTab, grokReply, duetMessage, event
}

@MainActor
final class MochiModel: ObservableObject {
    @Published var items: [AttentionItem] = [] { didSet { if hovered { holdHeadline() } } }
    @Published var hovered = false {
        didSet {
            guard hovered != oldValue else { return }
            if hovered { holdHeadline() } else { tidyUp() }
        }
    }
    @Published var presenting = false
    @Published var nagging = false
    @Published var metrics = IslandMetrics()
    /// The bubble under the mouse. Kept here because @State needs Xcode's macro plugin.
    @Published var hoveredItem: UUID?

    /// Seconds an item can wait before Mochi starts nagging, and between nags after that.
    var nagDelay: TimeInterval = 180
    var nagRepeat: TimeInterval = 300

    var presentUntil = Date.distantPast
    private var insideSince: Date?
    private var lastInside = Date.distantPast

    static let wing: CGFloat = 44
    /// Black frame around the meadow and the notepad.
    static let frame: CGFloat = 6
    /// Always the same, so the bubble never moves when the notepad opens under it.
    static let gardenHeight: CGFloat = 126
    /// Alerts listed under "Needs you" before "+2 more".
    static let shownAlerts = 3

    var visibleItems: [AttentionItem] { items.filter { $0.snoozedUntil == nil } }
    var expanded: Bool { hovered || presenting || typing || keepOpen }
    /// True once anything has been ignored long enough to be nagged about.
    var restless: Bool { visibleItems.contains { $0.lastNagAt != nil && interrupts($0) } }
    /// Holds the panel open for the live window test.
    @Published var keepOpen = false

    // MARK: Focus (see MochiModel+Focus.swift)

    @Published var focus: Focus? {
        didSet {
            guard focus != oldValue else { return }
            if oldValue?.isRunning == true, focus?.isRunning != true { quietEndedAt = Date() }
            saveFocus()
            if hovered { holdHeadline() }
        }
    }
    @Published var focusPrompt: FocusPrompt? { didSet { if hovered { holdHeadline() } } }
    /// The question on screen has gone a minute without an answer.
    @Published var promptStale = false
    @Published var setup: FocusSetup?
    /// Time focused so far, as last drawn.
    @Published var shownElapsed: TimeInterval = 0
    var lastChoice = FocusStore()
    var focusFile: URL?
    var promptUntil = Date.distantPast
    /// Alerts held back during a session start counting towards a nag from here.
    var quietEndedAt = Date.distantPast
    /// The setup card is never shorter than the notepad it replaced, so it does not slip from under the mouse.
    var setupFloor: CGFloat = 0
    var quack: () -> Void = { Quack.play() }

    // MARK: Calendar (see MochiModel+Calendar.swift)

    var events: [DayEvent] = []
    @Published var agenda = Agenda()
    @Published var calendarAccess = Permission.unknown
    @Published var calendars: [CalendarChoice] = []
    var hiddenCalendars = Set(UserDefaults.standard.stringArray(forKey: "hiddenCalendars") ?? [])
    @Published var showAllEvents = false
    @Published var hoveredEvent: String?
    var announced: [String: Announced] = [:]
    var lastCalendarTick = Date.distantPast

    // MARK: The one bubble

    /// What the bubble holds on to while the mouse is on Mochi, so it never swaps under a click.
    @Published private var held: Headline?
    @Published var showAllAlerts = false

    var headline: Headline {
        if let held, stillStands(held) { return held }
        return Headline.pick(visibleItems, session: session, asking: focusPrompt != nil, stale: promptStale)
    }

    private func stillStands(_ headline: Headline) -> Bool {
        switch headline {
        case .alert(let id): visibleItems.contains { $0.id == id }
        case .focus: focus != nil && focusPrompt == nil
        case .ask: focusPrompt != nil
        case .allClear: false
        }
    }

    var headlineItem: AttentionItem? {
        guard case .alert(let id) = headline else { return nil }
        return visibleItems.first { $0.id == id }
    }

    /// Everything waiting that is not already in the bubble.
    private var otherItems: [AttentionItem] {
        let top = headlineItem?.id
        return visibleItems.filter { $0.id != top }
    }

    var alertRows: [AttentionItem] { showAllAlerts ? otherItems : Array(otherItems.prefix(MochiModel.shownAlerts)) }
    var hiddenAlerts: Int { otherItems.count - alertRows.count }

    private func holdHeadline() {
        if let held, stillStands(held) { return }
        let next = Headline.pick(visibleItems, session: session, asking: focusPrompt != nil, stale: promptStale)
        if held != next { held = next }
    }

    /// The user did something that should change the bubble.
    func releaseBubble() {
        held = nil
        if hovered { holdHeadline() }
    }

    /// The panel closed: the next look starts fresh.
    private func tidyUp() {
        guard !typing else { return }
        held = nil
        setup = nil
        showAllAlerts = false
        showDone = false
        showAllEvents = false
        justTicked = []
    }

    // MARK: Today's list

    @Published private(set) var tasks: [DayTask] = []
    @Published var hoveredTask: UUID?
    /// The add-a-task field is open and has the keyboard.
    @Published var typing = false {
        didSet {
            guard typing != oldValue else { return }
            onTyping(typing)
            if !typing, !hovered { tidyUp() }
        }
    }
    /// Finished tasks are folded away unless the user asks for them.
    @Published var showDone = false
    /// Tasks ticked since the panel opened stay in view, struck through, until it closes.
    @Published private(set) var justTicked: Set<UUID> = []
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
    var shownTasks: [DayTask] { orderedTasks.filter { $0.doneAt == nil || showDone || justTicked.contains($0.id) } }
    /// Only when the user looks: something popping out shows the garden and bubble alone.
    var showsNotepad: Bool { hovered || typing || keepOpen }
    var notepadHeight: CGFloat { Notepad.height(alerts: alertRows.count, hidden: hiddenAlerts, today: todayRows) }

    func loadTasks(from file: URL, now: Date = Date()) {
        tasksFile = file
        tasks = TaskFile.load(file).rolledOver(to: now)
        loadFocus(beside: file, now: now)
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
        if finishing { justTicked.insert(task.id) }
        if finishing, task.id == focus?.taskID { endFocus() }
        setTasks(tasks.map { var t = $0; if t.id == task.id { t.doneAt = finishing ? Date() : nil }; return t })
        if finishing { react(openTasks == 0 ? .done : .happy, for: openTasks == 0 ? 2.5 : 1.2) }
    }

    func moveToTop(_ task: DayTask) { setTasks([task] + tasks.filter { $0.id != task.id }) }

    func remove(_ task: DayTask) {
        if editingTask == task.id { cancelDraft() }
        if task.id == focus?.taskID { endFocus() }
        if task.id == setup?.taskID { setup = nil }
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

    /// Wider while focusing, to fit the clock.
    var wingWidth: CGFloat { focus == nil ? MochiModel.wing : 56 }
    static let growBarHeight: CGFloat = 8

    var collapsedSize: CGSize {
        let gap = metrics.hasNotch ? metrics.notchWidth : 6
        return CGSize(width: gap + wingWidth * 2, height: metrics.menuBarHeight + (focus == nil ? 0 : MochiModel.growBarHeight))
    }

    var expandedSize: CGSize {
        var height = metrics.menuBarHeight + MochiModel.gardenHeight + MochiModel.frame
        if showsNotepad {
            height += (setup.map { max(SetupCard.height(custom: $0.custom), setupFloor) } ?? notepadHeight) + MochiModel.frame
        }
        return CGSize(width: max(460, collapsedSize.width + 150), height: height)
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
        if let hovering = visibleItems.first(where: { $0.id == hoveredItem }) { return pose(for: hovering) }
        if setup != nil { return .idle }
        switch headline {
        case .ask:
            switch focusPrompt {
            case .finished: return .done
            case .drifted: return .idle
            default: return .alert
            }
        case .focus: return .idle
        case .alert: return headlineItem.map(pose(for:)) ?? .idle
        case .allClear: return openTasks > 0 ? .idle : .bath
        }
    }

    private func pose(for item: AttentionItem) -> Pose {
        switch item.kind {
        case .waiting: return .deliver
        case .finished: return .done
        case .failed: return .worry
        case .tab, .event: return .alert
        }
    }

    func react(_ pose: Pose, for seconds: TimeInterval) {
        reaction = pose
        reactionUntil = Date().addingTimeInterval(seconds)
        present(for: seconds)
    }

    // MARK: Items

    func add(_ item: AttentionItem) {
        items.insert(item, at: 0)
        if interrupts(item) { present(for: 6) }
    }

    /// An alert from outside (the inbox). Replaces any earlier alert with the same key.
    func receive(_ item: AttentionItem) {
        let replacesHeld = item.key != nil && items.contains { $0.key == item.key && .alert($0.id) == held }
        if let key = item.key { items.removeAll { $0.key == key } }
        if item.quiet { items.insert(item, at: 0) } else { add(item) }
        if replacesHeld { held = .alert(item.id) }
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
        go(to: item.target)
        dismiss(item)
        react(.happy, for: 1.4)
    }

    func go(to target: Target) {
        switch target {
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
        case .event:
            let start = Date() + 480
            setEvents(events + [DayEvent(id: "test-\(start.timeIntervalSince1970)", title: "Test event", start: start, end: start + 1800)])
        }
    }

    // MARK: Timing

    /// A question was answered: let the pop-up go.
    func settlePopup() {
        presentUntil = min(presentUntil, Date().addingTimeInterval(1.2))
    }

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
        tickFocus(now)
        tickCalendar(now)

        // Snoozed items come back as if they just arrived.
        for i in items.indices {
            if let until = items[i].snoozedUntil, until <= now {
                items[i].snoozedUntil = nil
                items[i].arrivedAt = now
                items[i].lastNagAt = nil
                if interrupts(items[i]) { present(for: 6) }
            }
        }

        // Nag about anything that has waited too long.
        var shouldNag = false
        for i in items.indices where items[i].snoozedUntil == nil && !items[i].quiet && items[i].source != .calendar && interrupts(items[i]) {
            let since = max(items[i].lastNagAt ?? items[i].arrivedAt, quietEndedAt)
            let limit = items[i].lastNagAt == nil ? nagDelay : nagRepeat
            if now.timeIntervalSince(since) >= limit {
                items[i].lastNagAt = now
                shouldNag = true
            }
        }
        if shouldNag {
            if !nagging { nagging = true }
            present(for: 8)
            quack()
        }

        if reaction != nil, now >= reactionUntil { reaction = nil }

        let nextFace = Face.at(now, waiting: !visibleItems.isEmpty || focus != nil, restless: restless)
        if face != nextFace { face = nextFace }

        let stillPresenting = now < presentUntil
        if presenting != stillPresenting { presenting = stillPresenting }
        if !stillPresenting, nagging { nagging = false }
    }
}
