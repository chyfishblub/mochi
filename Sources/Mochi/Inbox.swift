import AppKit

/// Other programs talk to Mochi by dropping small JSON files into its inbox folder.
/// The Claude hook script (hooks/claude-hook.sh) is the first of them.
///
///   { "action": "add", "key": "claude:<session>", "source": "claude", "kind": "waiting",
///     "title": "...", "detail": "...", "url": "claude://...", "sourceApp": "<bundle id>" }
///   { "action": "clear", "key": "claude:<session>" }
struct InboxMessage: Decodable {
    var action: String
    var key: String
    var source: String?
    /// waiting, finished, failed or tab
    var kind: String?
    var title: String?
    var detail: String?
    var url: String?
    var bundleID: String?
    /// The app the alert came from. If the user is already in that app, Mochi stays quiet.
    var sourceApp: String?
}

@MainActor
enum Inbox {
    static let folder: URL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Mochi/inbox", isDirectory: true)

    static func prepare() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    static func drain(into model: MochiModel) {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: folder.path) else { return }
        for name in names.sorted() where name.hasSuffix(".json") {
            let file = folder.appendingPathComponent(name)
            defer { try? fm.removeItem(at: file) }
            guard let data = try? Data(contentsOf: file),
                  let message = try? JSONDecoder().decode(InboxMessage.self, from: data) else { continue }
            handle(message, model: model)
        }
    }

    private static func handle(_ m: InboxMessage, model: MochiModel) {
        guard m.action == "add" else {
            model.clear(key: m.key)
            return
        }
        let source: Source
        switch m.source {
        case "chrome": source = .chrome
        case "grok": source = .grok
        case "duet": source = .duet
        default: source = .claude
        }
        let kind: Kind
        switch m.kind {
        case "finished": kind = .finished
        case "failed": kind = .failed
        case "tab": kind = .tab
        default: kind = .waiting
        }
        var target = Target.none
        if let s = m.url, let url = URL(string: s) {
            target = .url(url)
        } else if let id = m.bundleID {
            target = .app(bundleID: id)
        }
        var item = AttentionItem(source: source, kind: kind, title: m.title ?? "Something needs you", detail: m.detail ?? "", target: target)
        item.key = m.key
        if let app = m.sourceApp, NSWorkspace.shared.frontmostApplication?.bundleIdentifier == app {
            item.quiet = true
        }
        model.receive(item)
    }
}
