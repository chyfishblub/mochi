import AppKit

/// Reads the unread count many sites put in their tab title: "(3) Slack", "Inbox (12) - …".
enum TabTitle {
    static func unread(_ title: String) -> Int {
        let t = title.trimmingCharacters(in: .whitespaces)
        if let m = t.firstMatch(of: /^[\p{P}\p{S}\s]{0,3}[(\[](\d{1,4})\+?[)\]]/) { return Int(m.1) ?? 0 }
        if let m = t.firstMatch(of: /^(?i:inbox)\s*\((\d[\d,.]*)\)/) { return Int(m.1.filter(\.isNumber)) ?? 0 }
        return 0
    }

    /// The title without its count, for showing in a bubble.
    static func clean(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespaces)
            .replacing(/^[\p{P}\p{S}\s]{0,3}[(\[]\d{1,4}\+?[)\]]\s*/, with: "")
            .replacing(/^((?i:inbox))\s*\(\d[\d,.]*\)/) { String($0.1) }
    }
}

struct ChromeTab: Equatable, Sendable {
    var id: String
    var window: String
    var title: String
    var url: String
}

enum Permission: Sendable { case unknown, granted, denied, notRunning }

/// Looks at Chrome's tab titles every few seconds using Chrome's own scripting support, so no
/// extension is needed. macOS asks the user once. Titles stay in memory; incognito is skipped.
final class ChromeWatcher: @unchecked Sendable {
    static let bundleID = "com.google.Chrome"

    struct Reading: Sendable {
        var permission: Permission
        var tabs: [ChromeTab]?
        /// The tab in Chrome's front window.
        var activeTab: String?
    }

    /// Chrome can be slow to answer, so it is never asked from the main thread.
    private let queue = DispatchQueue(label: "mochi.chrome", qos: .utility)
    @MainActor private var busy = false

    @MainActor func poll(_ done: @escaping @MainActor (Reading) -> Void) {
        guard !busy else { return }
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty else {
            done(Reading(permission: .notRunning)); return
        }
        busy = true
        queue.async {
            let reading = self.read()
            DispatchQueue.main.async { MainActor.assumeIsolated { self.busy = false; done(reading) } }
        }
    }

    /// Brings the exact tab to the front, wherever it has moved to since.
    @MainActor func show(tab id: String) {
        queue.async {
            let everyWindow = Self.every("cwin", in: .null())
            let windows = Self.strings(self.get("ID  ", of: everyWindow))
            let tabs = self.get("ID  ", of: Self.every("CrTb", in: everyWindow))
            for (w, window) in windows.enumerated() {
                guard let t = Self.strings(tabs?.atIndex(w + 1)).firstIndex(of: id) else { continue }
                let target = Self.object("cwin", form: "ID  ", NSAppleEventDescriptor(string: window), in: .null())
                self.set("acTI", of: target, to: Int32(t + 1))
                self.set("pidx", of: target, to: 1)
                break
            }
            DispatchQueue.main.async {
                // A background app may not activate another one directly; opening it always works.
                if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) {
                    NSWorkspace.shared.openApplication(at: app, configuration: .init())
                }
            }
        }
    }

    private func read() -> Reading {
        let app = NSAppleEventDescriptor(bundleIdentifier: Self.bundleID)
        switch AEDeterminePermissionToAutomateTarget(app.aeDesc, typeWildCard, typeWildCard, true) {
        case noErr: break
        case OSStatus(procNotFound): return Reading(permission: .notRunning)
        case OSStatus(errAEEventNotPermitted): return Reading(permission: .denied)
        default: return Reading(permission: .unknown)
        }
        let everyWindow = Self.every("cwin", in: .null())
        let everyTab = Self.every("CrTb", in: everyWindow)
        let windows = Self.strings(get("ID  ", of: everyWindow))
        let modes = Self.strings(get("mode", of: everyWindow))
        guard let ids = get("ID  ", of: everyTab), let titles = get("pnam", of: everyTab), let urls = get("URL ", of: everyTab),
              modes.count == windows.count, ids.numberOfItems == windows.count,
              titles.numberOfItems == windows.count, urls.numberOfItems == windows.count else {
            return Reading(permission: .granted)   // Chrome was busy or changing: try again next time.
        }
        var tabs: [ChromeTab] = []
        for (w, window) in windows.enumerated() where modes[w] != "incognito" {
            let i = Self.strings(ids.atIndex(w + 1)), t = Self.strings(titles.atIndex(w + 1)), u = Self.strings(urls.atIndex(w + 1))
            guard i.count == t.count, i.count == u.count else { return Reading(permission: .granted) }
            for n in i.indices { tabs.append(ChromeTab(id: i[n], window: window, title: t[n], url: u[n])) }
        }
        let front = Self.object("cwin", form: "indx", NSAppleEventDescriptor(int32: 1), in: .null())
        let active = get("ID  ", of: Self.property("acTa", of: front))?.stringValue
        return Reading(permission: .granted, tabs: tabs, activeTab: active)
    }

    // MARK: Apple events

    private func get(_ property: String, of object: NSAppleEventDescriptor) -> NSAppleEventDescriptor? {
        send("getd", Self.property(property, of: object), data: nil)
    }

    private func set(_ property: String, of object: NSAppleEventDescriptor, to value: Int32) {
        _ = send("setd", Self.property(property, of: object), data: NSAppleEventDescriptor(int32: value))
    }

    private func send(_ event: String, _ object: NSAppleEventDescriptor, data: NSAppleEventDescriptor?) -> NSAppleEventDescriptor? {
        let e = NSAppleEventDescriptor(
            eventClass: Self.code("core"), eventID: Self.code(event),
            targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: Self.bundleID),
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        e.setParam(object, forKeyword: keyDirectObject)
        if let data { e.setParam(data, forKeyword: keyAEData) }
        let reply = try? e.sendEvent(options: [.waitForReply, .neverInteract], timeout: 5)
        guard reply?.paramDescriptor(forKeyword: keyErrorNumber).map({ $0.int32Value == 0 }) ?? true else { return nil }
        return reply?.paramDescriptor(forKeyword: keyDirectObject)
    }

    private static func object(_ type: String, form: String, _ data: NSAppleEventDescriptor, in container: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: code(type)), forKeyword: AEKeyword(keyAEDesiredClass))
        record.setDescriptor(container, forKeyword: AEKeyword(keyAEContainer))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: code(form)), forKeyword: AEKeyword(keyAEKeyForm))
        record.setDescriptor(data, forKeyword: AEKeyword(keyAEKeyData))
        return record.coerce(toDescriptorType: typeObjectSpecifier) ?? record
    }

    private static func property(_ name: String, of object: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        self.object("prop", form: "prop", NSAppleEventDescriptor(typeCode: code(name)), in: object)
    }

    private static func every(_ type: String, in container: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        var all = code("all ")
        let ordinal = NSAppleEventDescriptor(descriptorType: typeAbsoluteOrdinal, bytes: &all, length: 4) ?? .null()
        return object(type, form: "indx", ordinal, in: container)
    }

    private static func strings(_ list: NSAppleEventDescriptor?) -> [String] {
        guard let list, list.numberOfItems > 0 else { return [] }
        return (1...list.numberOfItems).map { list.atIndex($0)?.stringValue ?? "" }
    }

    private static func code(_ s: String) -> OSType { s.utf8.reduce(0) { $0 << 8 | OSType($1) } }
}
