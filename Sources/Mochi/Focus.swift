import Foundation

/// One focus session. Every function takes `now`, so it can be tested without waiting.
struct Focus: Codable, Equatable {
    enum CheckIn: String, Codable, CaseIterable {
        case off, every30, hourly, halfway
        var label: String {
            switch self {
            case .off: "Off"
            case .every30: "30 min"
            case .hourly: "1 h"
            case .halfway: "Halfway"
            }
        }
    }

    /// MOCHI_FOCUS_SPEED=60 runs a minute every second, for testing.
    static let speed = ProcessInfo.processInfo.environment["MOCHI_FOCUS_SPEED"].flatMap(Double.init) ?? 1

    var taskID: UUID
    private(set) var length: TimeInterval
    var checkIn: CheckIn
    /// Time focused before the latest resume.
    private(set) var banked: TimeInterval = 0
    private(set) var runningSince: Date?
    /// Check-ins up to here are dealt with.
    private(set) var checkedUntil: TimeInterval = 0
    /// Paused because the Mac went to sleep, so Mochi should ask before carrying on.
    var sleeping = false

    init(taskID: UUID, length: TimeInterval, checkIn: CheckIn, now: Date = Date()) {
        self.taskID = taskID
        self.length = length
        self.checkIn = checkIn
        runningSince = now
    }

    var isRunning: Bool { runningSince != nil }

    func elapsed(_ now: Date) -> TimeInterval {
        let sinceResume = runningSince.map { max(0, now.timeIntervalSince($0)) * Focus.speed } ?? 0
        return min(length, banked + sinceResume)
    }

    func remaining(_ now: Date) -> TimeInterval { length - elapsed(now) }

    var checkPoints: [TimeInterval] {
        switch checkIn {
        case .off: []
        case .every30: Array(stride(from: 1800, to: length, by: 1800))
        case .hourly: Array(stride(from: 3600, to: length, by: 3600))
        case .halfway: [length / 2]
        }
    }

    mutating func pause(_ now: Date) {
        banked = elapsed(now)
        runningSince = nil
    }

    mutating func resume(_ now: Date) {
        if runningSince == nil { runningSince = now }
        sleeping = false
    }

    mutating func extend(by seconds: TimeInterval, now: Date) {
        let done = elapsed(now)
        let halfwayGone = checkIn == .halfway && done >= length / 2
        if runningSince != nil { banked = done; runningSince = now }
        checkedUntil = max(checkedUntil, done)
        length += seconds
        if halfwayGone { checkedUntil = max(checkedUntil, length / 2) }
    }

    /// The check-in that has just come due, if any. Several missed at once count as one.
    mutating func takeCheckIn(_ now: Date) -> TimeInterval? {
        let done = elapsed(now)
        guard isRunning, done < length, let due = checkPoints.last(where: { $0 > checkedUntil && $0 <= done }) else { return nil }
        checkedUntil = due
        return due
    }

    mutating func skip(to target: TimeInterval, now: Date) {
        banked = min(max(0, target), length)
        if runningSince != nil { runningSince = now }
    }
}

/// The session in progress and the last choices, kept in one small file beside the task list.
struct FocusStore: Codable, Equatable {
    var current: Focus?
    var length: TimeInterval = 3600
    var checkIn: Focus.CheckIn = .halfway

    static func load(_ file: URL) -> FocusStore {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(FocusStore.self, from: $0) } ?? FocusStore()
    }

    func save(to file: URL) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
}

/// How times read in the panel.
enum FocusText {
    /// "1 h 19 min", "41 min", "2 h"
    static func span(_ seconds: TimeInterval, roundingUp: Bool = false) -> String {
        let minutes = Int((seconds / 60).rounded(roundingUp ? .up : .down))
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }

    /// The little clock beside the notch: "2:41", then "41m".
    static func clock(_ remaining: TimeInterval) -> String {
        let minutes = Int((remaining / 60).rounded(.up))
        return minutes < 60 ? "\(minutes)m" : String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    /// "1 hour", "2 hours", "30 minutes", "1 h 30 min"
    static func milestone(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded())
        if minutes < 60 { return minutes == 1 ? "1 minute" : "\(minutes) minutes" }
        if minutes % 60 == 0 { return minutes == 60 ? "1 hour" : "\(minutes / 60) hours" }
        return "\(minutes / 60) h \(minutes % 60) min"
    }
}
