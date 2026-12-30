import Foundation

/// A calendar the user can switch off from the right-click menu.
struct CalendarChoice: Identifiable, Equatable {
    let id: String
    let name: String
    let account: String
}

extension MochiModel {
    enum Announced { case soon, started }

    static let headsUp: TimeInterval = 600
    /// How long after the start an event is still worth popping out for, and how long that alert stays.
    static let startGrace: TimeInterval = 300
    /// Upcoming events listed before "+2 later".
    static let shownEvents = 3

    private var activeEvents: [DayEvent] { events.filter { !hiddenCalendars.contains($0.calendar) } }

    // MARK: The list

    /// One leftover event is shown rather than folded, since the fold would take the same space.
    var eventLines: [Agenda.Line] {
        showAllEvents || agenda.timed.count <= Self.shownEvents + 1 ? agenda.timed : Array(agenda.timed.prefix(Self.shownEvents))
    }
    var hiddenEvents: Int { agenda.timed.count - eventLines.count }

    /// Lines under "Today": all-day events, timed events, the "+2 later" line and tasks.
    var todayRows: Int {
        (agenda.allDay.isEmpty ? 0 : 1) + eventLines.count + (hiddenEvents > 0 ? 1 : 0) + shownTasks.count
    }

    /// Under "All clear!".
    var nextUp: String? {
        if let now = agenda.timed.last(where: \.running) { return "Now: \(now.event.title), until \(now.event.end.clockTime)" }
        return agenda.timed.first.map { "Next at \($0.event.start.clockTime): \($0.event.title)" }
    }

    // MARK: Reading

    func setEvents(_ new: [DayEvent], now: Date = Date()) {
        events = new
        eventsChanged(now)
    }

    func setCalendar(_ id: String, shown: Bool) {
        if shown { hiddenCalendars.remove(id) } else { hiddenCalendars.insert(id) }
        UserDefaults.standard.set(Array(hiddenCalendars), forKey: "hiddenCalendars")
        eventsChanged(Date())
    }

    private func eventsChanged(_ now: Date) {
        let keys = Set(activeEvents.map(Self.key))
        // Deleted or moved: the old alert goes with it.
        if items.contains(where: { $0.source == .calendar && !keys.contains($0.key ?? "") }) {
            items.removeAll { $0.source == .calendar && !keys.contains($0.key ?? "") }
        }
        announced = announced.filter { keys.contains("event:\($0.key)") }
        lastCalendarTick = .distantPast
        tickCalendar(now)
    }

    // MARK: Alerts

    private static func key(_ event: DayEvent) -> String { "event:\(event.id)" }

    func event(for item: AttentionItem) -> DayEvent? {
        guard item.source == .calendar else { return nil }
        return events.first { Self.key($0) == item.key }
    }

    func tickCalendar(_ now: Date) {
        guard abs(now.timeIntervalSince(lastCalendarTick)) >= 1 else { return }
        lastCalendarTick = now

        let fresh = Agenda(activeEvents, now: now)
        if agenda != fresh { agenda = fresh }

        for event in activeEvents where !event.fillsDay {
            let wait = event.start.timeIntervalSince(now)
            let over = now >= event.end || wait <= -Self.startGrace
            if over {
                if !hovered { clear(key: Self.key(event)) }
            } else if wait <= Self.headsUp {
                let stage = wait > 0 ? Announced.soon : .started
                if announced[event.id] != stage {
                    announced[event.id] = stage
                    announce(event, stage, now)
                } else {
                    refreshWords(event, now)
                }
            }
        }
    }

    private func announce(_ event: DayEvent, _ stage: Announced, _ now: Date) {
        // Already working on it.
        if focus?.isRunning == true, focusTask.map({ sameTitle($0.title, event.title) }) == true {
            clear(key: Self.key(event))
            return
        }
        if stage == .started, event.isMeeting, focus?.isRunning == true { pauseOrResume(now: now) }
        receive(AttentionItem(source: .calendar, kind: .event, title: event.title, detail: words(event, now),
                              target: Self.target(event), key: Self.key(event)))
        present(for: stage == .soon ? 15 : 30)
    }

    /// Keeps "In 8 min" counting down.
    private func refreshWords(_ event: DayEvent, _ now: Date) {
        guard let i = items.firstIndex(where: { $0.key == Self.key(event) }) else { return }
        let detail = words(event, now)
        if items[i].detail != detail { items[i].detail = detail }
        if items[i].title != event.title { items[i].title = event.title }
    }

    private func words(_ event: DayEvent, _ now: Date) -> String {
        let wait = event.start.timeIntervalSince(now)
        return "\(wait > 0 ? "In \(FocusText.span(wait, roundingUp: true))" : "Starting now") · \(event.hours)"
    }

    /// From a click on its line.
    func show(_ event: DayEvent) {
        go(to: Self.target(event))
        clear(key: Self.key(event))
        react(.happy, for: 1.4)
    }

    private static func target(_ event: DayEvent) -> Target {
        event.link.map(Target.url) ?? .app(bundleID: "com.apple.iCal")
    }

    // MARK: Focusing on a block

    private func sameTitle(_ a: String, _ b: String) -> Bool {
        a.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(b.trimmingCharacters(in: .whitespaces)) == .orderedSame
    }

    /// Opens the timer for a blocked time, set to what is left of it. The task joins the list on Start.
    func openSetup(for event: DayEvent, now: Date = Date()) {
        let existing = tasks.first { $0.doneAt == nil && sameTitle($0.title, event.title) }
        let task = existing ?? DayTask(title: event.title)
        openSetup(for: task)
        let left = event.end.timeIntervalSince(max(now, event.start))
        let length = min(8 * 3600, max(300, (left / 300).rounded(.down) * 300))
        setup?.length = length
        setup?.custom = !FocusSetup.presets.contains { $0.1 == length }
        if existing == nil { setup?.newTask = task }
        clear(key: Self.key(event))
    }

    /// The first thing on the calendar that the session being set up would run into.
    func setupClash(now: Date = Date()) -> DayEvent? {
        guard let setup else { return nil }
        return agenda.timed.map(\.event).first {
            $0.start > now && $0.start < now + setup.length && !sameTitle($0.title, setupTask?.title ?? "")
        }
    }
}
