import EventKit
import Foundation

/// Reads events from the Mac's own calendar, which already syncs with Google. Never changes anything.
@MainActor
final class CalendarWatcher {
    private let model: MochiModel
    private let store = EKEventStore()
    private let queue = DispatchQueue(label: "mochi.calendar")
    private var lastLoad = Date.distantPast
    private var lastRefresh = Date.distantPast
    private var lastCheck = Date.distantPast
    private var changed = false

    init(model: MochiModel) {
        self.model = model
        // Made-up events for tests and previews.
        if let path = ProcessInfo.processInfo.environment["MOCHI_CALENDAR"] {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let data = FileManager.default.contents(atPath: path), let events = try? decoder.decode([DayEvent].self, from: data) {
                model.setEvents(events)
            } else {
                print("could not read \(path)")
            }
            return
        }
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.changed = true }
        }
        checkAccess()
        if model.calendarAccess == .unknown {
            store.requestFullAccessToEvents { [weak self] _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.checkAccess() } }
            }
        }
    }

    private func checkAccess() {
        let access: Permission
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: access = .granted
        case .notDetermined: access = .unknown
        default: access = .denied
        }
        guard model.calendarAccess != access else { return }
        model.calendarAccess = access
        if access == .granted {
            store.reset()
            lastLoad = .distantPast
        } else {
            model.setEvents([])
        }
    }

    func tick(now: Date) {
        guard ProcessInfo.processInfo.environment["MOCHI_CALENDAR"] == nil else { return }
        if now.timeIntervalSince(lastCheck) >= 10 {
            lastCheck = now
            checkAccess()
        }
        guard model.calendarAccess == .granted else { return }
        // Ask macOS to fetch from Google when the user looks, and every few minutes. It may decline.
        if now.timeIntervalSince(lastRefresh) >= (model.hovered ? 60 : 300) {
            lastRefresh = now
            queue.async { [store] in store.refreshSourcesIfNecessary() }
        }
        // Changes tend to arrive in bursts, so they are read at most once every two seconds.
        let age = now.timeIntervalSince(lastLoad)
        if age >= 300 || (changed && age >= 2) {
            lastLoad = now
            changed = false
            load(now)
        }
    }

    private func load(_ now: Date) {
        queue.async { [store, weak self] in
            let midnight = Calendar.current.startOfDay(for: now)
            let found = store.events(matching: store.predicateForEvents(withStart: midnight, end: midnight + 2 * 86_400, calendars: nil))
            let events = found.compactMap(Self.read)
            let calendars = store.calendars(for: .event).map { CalendarChoice(id: $0.calendarIdentifier, name: $0.title, account: $0.source?.title ?? "") }
                .sorted { ($0.account, $0.name) < ($1.account, $1.name) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.model.calendarAccess == .granted else { return }
                    if self.model.calendars != calendars { self.model.calendars = calendars }
                    self.model.setEvents(events)
                }
            }
        }
    }

    /// Nil for events that were cancelled or that the user declined.
    nonisolated private static func read(_ event: EKEvent) -> DayEvent? {
        guard event.status != .canceled, let start = event.startDate, let end = event.endDate else { return nil }
        let people = event.attendees ?? []
        if people.contains(where: { $0.isCurrentUser && $0.participantStatus == .declined }) { return nil }
        return DayEvent(
            id: "\(event.calendarItemIdentifier)|\(Int(start.timeIntervalSince1970))",
            title: event.title?.isEmpty == false ? event.title : "Untitled event",
            start: start, end: end, allDay: event.isAllDay,
            link: MeetingLink.find(in: [event.url?.absoluteString, event.location, event.notes]),
            guests: people.contains { !$0.isCurrentUser },
            calendar: event.calendar?.calendarIdentifier ?? ""
        )
    }
}
