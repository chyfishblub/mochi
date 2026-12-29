import AppKit

/// Reads the red number on an app's Dock icon. macOS lists it for every running app, so this
/// needs no permission and nothing from the app itself.
final class BadgeWatcher: @unchecked Sendable {
    private let queue = DispatchQueue(label: "mochi.badges", qos: .utility)
    @MainActor private var busy = false

    /// Calls back with the badge count of each app: 0 for none, 1 for a plain dot.
    @MainActor func poll(_ bundleIDs: [String], _ done: @escaping @MainActor ([String: Int]) -> Void) {
        guard !busy else { return }
        guard !bundleIDs.isEmpty else { done([:]); return }
        busy = true
        queue.async {
            let counts = Self.read(bundleIDs)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.busy = false
                    if let counts { done(counts) }
                }
            }
        }
    }

    private static func read(_ bundleIDs: [String]) -> [String: Int]? {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/lsappinfo")
        p.arguments = ["-all", "list"]
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        var counts: [String: Int] = [:]
        for line in text.split(separator: "\n") {
            guard let id = bundleIDs.first(where: { line.contains("\"CFBundleIdentifier\"=\"\($0)\"") }) else { continue }
            let label = line.firstMatch(of: /"StatusLabel"=\{ "label"="([^"]*)"/).map { String($0.1) } ?? ""
            counts[id] = label.isEmpty ? 0 : max(1, Int(label.filter(\.isNumber)) ?? 1)
        }
        return counts
    }
}
