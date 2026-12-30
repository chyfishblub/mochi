import Foundation

/// One calendar event, copied out of EventKit so the rest of Mochi can be tested without a calendar.
struct DayEvent: Codable, Identifiable, Equatable {
    /// Includes the start time, so a moved event counts as a new one and is announced again.
    var id: String
    var title: String
    var start: Date
    var end: Date
    var allDay = false
    var link: URL?
    var guests = false
    var calendar = ""

    /// Other people are involved. Anything else is time the user blocked for themself.
    var isMeeting: Bool { link != nil || guests }

    /// "2:00 – 3:00 PM", in the Mac's own time format.
    var hours: String { (start..<max(start, end)).formatted(date: .omitted, time: .shortened) }
}

extension Date {
    var clockTime: String { formatted(date: .omitted, time: .shortened) }
}

/// What is left of today.
struct Agenda: Equatable {
    struct Line: Equatable, Identifiable {
        var event: DayEvent
        var running: Bool
        var id: String { event.id }
    }

    var allDay: [String] = []
    var timed: [Line] = []

    init() {}

    init(_ events: [DayEvent], now: Date, calendar: Calendar = .current) {
        let midnight = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: midnight) ?? midnight + 86_400
        let today = events.filter { $0.start < tomorrow && $0.end > now }
        for event in today where event.fillsDay && !allDay.contains(event.title) { allDay.append(event.title) }
        timed = today.filter { !$0.fillsDay }
            .sorted { ($0.start, $0.end) < ($1.start, $1.end) }
            .map { Line(event: $0, running: $0.start <= now) }
    }
}

extension DayEvent {
    var fillsDay: Bool { allDay || end.timeIntervalSince(start) >= 86_400 }
}

/// Finds a video call link. Event text can come from strangers, so only known call hosts over https count.
enum MeetingLink {
    private static let hosts = ["meet.google.com", "zoom.us", "teams.microsoft.com", "teams.live.com"]

    static func find(in texts: [String?]) -> URL? {
        for text in texts.compactMap({ $0 }) {
            for match in text.matches(of: /https:\/\/[^\s<>"')\]]+/) {
                if let url = URL(string: String(match.output)), allowed(url) { return url }
            }
        }
        return nil
    }

    static func allowed(_ url: URL) -> Bool {
        guard url.scheme == "https", url.user() == nil, url.port == nil, let host = url.host()?.lowercased() else { return false }
        return hosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}
