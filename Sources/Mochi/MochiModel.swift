import AppKit
import SwiftUI

enum Source: Int {
    case claude, chrome, grok
    var name: String { ["Claude", "Chrome", "Grok"][rawValue] }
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
    case claudeWaiting, claudeFinished, claudeError, chromeTab, grokReply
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
    var expanded: Bool { hovered || presenting }
    /// True once anything has been ignored long enough to be nagged about.
    var restless: Bool { visibleItems.contains { $0.lastNagAt != nil } }

    // MARK: Geometry

    var collapsedSize: CGSize {
        let gap = metrics.hasNotch ? metrics.notchWidth : 6
        return CGSize(width: gap + MochiModel.wing * 2, height: metrics.menuBarHeight)
    }

    var expandedSize: CGSize {
        let count = visibleItems.count
        let rows = CGFloat(max(1, min(count, MochiModel.maxRows)))
        var content = rows * MochiModel.rowHeight + (rows - 1) * MochiModel.rowSpacing
        if count > MochiModel.maxRows { content += 22 }
        content = max(content, MochiModel.minContent)
        let width = max(460, collapsedSize.width + 150)
        return CGSize(width: width, height: metrics.menuBarHeight + content + MochiModel.padding * 2 + MochiModel.frame)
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
        guard let item = visibleItems.first(where: { $0.id == hoveredItem }) ?? visibleItems.first else { return .bath }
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

    func clear(key: String) {
        items.removeAll { $0.key == key }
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
