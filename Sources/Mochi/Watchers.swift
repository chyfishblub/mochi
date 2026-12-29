import AppKit

/// Turns what Chrome and the Dock show into bubbles. A bubble appears when an unread count goes
/// up while the user is looking elsewhere, and goes away once they look or the count clears.
@MainActor
final class Watchers {
    static let grokID = "com.anysphere.sand"

    private let model: MochiModel
    private let chrome = ChromeWatcher()
    private let badges = BadgeWatcher()
    private var tabCounts: [String: Int]?
    private var badgeCounts: [String: Int] = [:]
    private var lastPoll = Date.distantPast

    init(model: MochiModel) {
        self.model = model
        model.showChromeTab = { [chrome] in chrome.show(tab: $0) }
    }

    /// With MOCHI_LOG=<file>, notes what the watchers see (no tab titles), for testing.
    private let logFile = ProcessInfo.processInfo.environment["MOCHI_LOG"]
    private var lastNote = ""

    private func note(_ text: String) {
        guard let logFile, text != lastNote else { return }
        lastNote = text
        let old = (try? String(contentsOfFile: logFile, encoding: .utf8)) ?? ""
        try? (old + text + "\n").write(toFile: logFile, atomically: true, encoding: .utf8)
    }

    func tick(now: Date) {
        guard now.timeIntervalSince(lastPoll) >= 3 else { return }
        lastPoll = now
        chrome.poll { [weak self] in self?.chromeRead($0) }

        // Claude Duet's Mac app does not document its bundle ID, so it is recognised by name.
        var apps: [String: Source] = [:]
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            guard let id = app.bundleIdentifier else { continue }
            if id == Self.grokID { apps[id] = .grok }
            if app.localizedName == "Claude Duet" { apps[id] = .duet }
        }
        for id in badgeCounts.keys where apps[id] == nil {
            badgeCounts[id] = nil
            model.clear(key: "app:\(id)")
        }
        badges.poll(Array(apps.keys)) { [weak self] in self?.badgesRead($0, apps: apps) }
    }

    private func badgesRead(_ counts: [String: Int], apps: [String: Source]) {
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        for (id, count) in counts {
            guard let source = apps[id] else { continue }
            let before = badgeCounts[id]
            badgeCounts[id] = count
            let key = "app:\(id)"
            if count == 0 || front == id {
                model.clear(key: key)
            } else if count > (before ?? 0) {
                // Unread from before Mochi started is listed, but does not pop open.
                model.update(AttentionItem(
                    source: source, kind: .tab, title: "\(source.name) has something new", detail: "\(count) unread",
                    target: .app(bundleID: id), key: key, quiet: before == nil
                ))
            }
            note("badge: \(source.name) \(count), bubbles \(model.items.filter { $0.key == key }.map(\.detail))")
        }
    }

    private func chromeRead(_ reading: ChromeWatcher.Reading) {
        if reading.permission != .granted { note("chrome: \(reading.permission)") }
        if model.chrome != reading.permission { model.chrome = reading.permission }
        guard let tabs = reading.tabs else {
            if reading.permission == .notRunning {
                tabCounts = nil
                model.clear(prefix: "tab:")
            }
            return
        }
        let looking = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == ChromeWatcher.bundleID
        var counts: [String: Int] = [:]
        for tab in tabs {
            let count = TabTitle.unread(tab.title)
            counts[tab.id] = count
            let key = "tab:\(tab.id)"
            let url = URL(string: tab.url)
            let host = (url?.host() ?? "").replacing(/^www\./, with: "")
            if count == 0 || (looking && tab.id == reading.activeTab) || model.ignoredSites.contains(host) {
                model.clear(key: key)
                continue
            }
            // Tabs seen for the first time only set the starting count: old unread is not news.
            guard let before = tabCounts?[tab.id], count > before else { continue }
            let duet = host == "claude.ai" && url?.path().hasPrefix("/duet") == true
            let name = TabTitle.clean(tab.title)
            model.update(AttentionItem(
                source: duet ? .duet : .chrome, kind: .tab,
                title: duet ? "Claude Duet has something new" : (name.isEmpty ? host : name),
                detail: "\(count) unread · \(host)", target: .chromeTab(tab.id), key: key, site: duet ? nil : host
            ))
        }
        for id in (tabCounts ?? [:]).keys where counts[id] == nil { model.clear(key: "tab:\(id)") }
        tabCounts = counts
        let bubbles = model.items.filter { $0.key?.hasPrefix("tab:") == true }.map { "\($0.site ?? $0.source.name) \($0.detail.prefix(9))" }
        // Lets a test click the bubble of a local test page without a mouse.
        if logFile != nil, let item = model.items.first(where: { $0.site == "127.0.0.1" && $0.title.hasSuffix("autoclick") }) {
            note("chrome: clicked the test bubble")
            model.open(item)
        }
        note("chrome: \(tabs.count) tabs, \(counts.values.filter { $0 > 0 }.count) with unread, bubbles \(bubbles)")
    }
}
