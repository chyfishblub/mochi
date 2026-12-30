import Foundation

/// One line on today's list.
struct DayTask: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var addedAt = Date()
    var doneAt: Date?

    /// How many midnights the task has been through.
    func daysWaiting(now: Date = Date(), calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: addedAt), to: calendar.startOfDay(for: now)).day ?? 0
    }
}

extension Array where Element == DayTask {
    /// A new day keeps whatever is unfinished and clears what was finished on an earlier day.
    func rolledOver(to now: Date, calendar: Calendar = .current) -> [DayTask] {
        let midnight = calendar.startOfDay(for: now)
        return filter { $0.doneAt.map { $0 >= midnight } ?? true }
    }
}

/// The list lives in one small file on this Mac.
enum TaskFile {
    static var standard: URL {
        if let path = ProcessInfo.processInfo.environment["MOCHI_TASKS"] { return URL(fileURLWithPath: path) }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Mochi/tasks.json")
    }

    static func load(_ file: URL) -> [DayTask] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        if let tasks = try? JSONDecoder().decode([DayTask].self, from: data) { return tasks }
        // Never save over a list that could not be read.
        let aside = file.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.moveItem(at: file, to: aside)
        return []
    }

    static func save(_ tasks: [DayTask], to file: URL) {
        guard let data = try? JSONEncoder().encode(tasks) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
}
