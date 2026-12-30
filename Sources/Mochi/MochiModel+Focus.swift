import Foundation

/// What Mochi is asking about the focus session.
enum FocusPrompt: Equatable {
    case checkIn(TimeInterval)
    case drifted
    case finished
    case wake
}

/// The choices being made before a session starts.
struct FocusSetup: Equatable {
    var taskID: UUID
    var length: TimeInterval
    var checkIn: Focus.CheckIn
    var custom: Bool
    /// Set when focusing on a calendar block that is not on the list yet.
    var newTask: DayTask?

    static let presets: [(String, TimeInterval)] = [("25 min", 1500), ("1 h", 3600), ("2 h", 7200), ("4 h", 14400)]
}

extension MochiModel {
    var focusTask: DayTask? { tasks.first { $0.id == focus?.taskID } }
    var setupTask: DayTask? { setup?.newTask ?? tasks.first { $0.id == setup?.taskID } }

    var session: Headline.Session {
        guard let focus else { return .none }
        return focus.isRunning ? .running : .paused
    }

    /// While focusing, only Claude questions and failures may pop out, nag or quack. Calendar events may pop out.
    func interrupts(_ item: AttentionItem) -> Bool { focus?.isRunning != true || item.isUrgent || item.source == .calendar }

    // MARK: Starting

    func openSetup(for task: DayTask) {
        setupFloor = showsNotepad ? notepadHeight : 0
        let presets = FocusSetup.presets.map(\.1)
        setup = FocusSetup(taskID: task.id, length: lastChoice.length, checkIn: lastChoice.checkIn,
                           custom: !presets.contains(lastChoice.length))
    }

    func startFocus(now: Date = Date()) {
        guard let setup else { return }
        lastChoice.length = setup.length
        lastChoice.checkIn = setup.checkIn
        self.setup = nil
        if let task = setup.newTask { setTasks(tasks + [task]) }
        focusPrompt = nil
        focus = Focus(taskID: setup.taskID, length: setup.length, checkIn: setup.checkIn, now: now)
        releaseBubble()
        updateShownElapsed(now)
    }

    // MARK: While it runs

    func pauseOrResume(now: Date = Date()) {
        guard var session = focus else { return }
        if session.isRunning { session.pause(now) } else { session.resume(now) }
        focusPrompt = nil
        focus = session
        updateShownElapsed(now)
    }

    func extendFocus(minutes: Double, now: Date = Date()) {
        focus?.extend(by: minutes * 60, now: now)
        updateShownElapsed(now)
    }

    func finishEarly(now: Date = Date()) {
        focus?.pause(now)
        updateShownElapsed(now)
        ask(.finished, sound: false)
    }

    func endFocus() {
        focusPrompt = nil
        focus = nil
        settlePopup()
    }

    // MARK: Answers

    func stillOnIt() {
        focusPrompt = nil
        settlePopup()
        react(.happy, for: 1.2)
    }

    func drifted() { ask(.drifted, sound: false) }

    func backToIt() { stillOnIt() }

    func takeBreak(now: Date = Date()) {
        focusPrompt = nil
        pauseOrResume(now: now)
        settlePopup()
    }

    func carryOn(now: Date = Date()) {
        focus?.resume(now)
        focusPrompt = nil
        settlePopup()
    }

    func tickOffFocus() {
        if let task = focusTask { toggle(task) } else { endFocus() }
    }

    func addHalfHour(now: Date = Date()) {
        focus?.extend(by: 1800, now: now)
        focus?.resume(now)
        focusPrompt = nil
        updateShownElapsed(now)
        settlePopup()
    }

    // MARK: Timing

    func ask(_ prompt: FocusPrompt, sound: Bool = true, now: Date = Date()) {
        promptStale = false
        focusPrompt = prompt
        promptUntil = now.addingTimeInterval(60)
        present(for: 60)
        if sound { quack() }
    }

    func tickFocus(_ now: Date) {
        if var session = focus, session.isRunning {
            if session.elapsed(now) >= session.length {
                session.pause(now)
                focus = session
                ask(.finished, now: now)
            } else if let point = session.takeCheckIn(now) {
                focus = session
                ask(.checkIn(point), now: now)
            }
        }
        // An unanswered check-in goes away by itself. Finishing and waking wait for an answer.
        switch focusPrompt {
        case .checkIn, .drifted:
            if now >= promptUntil, !hovered { focusPrompt = nil }
        case .finished, .wake:
            if now >= promptUntil, !hovered, !promptStale { promptStale = true }
        case nil: break
        }
        updateShownElapsed(now)
    }

    /// Published in five second steps, so an open clock costs almost nothing.
    func updateShownElapsed(_ now: Date) {
        let value = focus.map { $0.elapsed(now) >= $0.length ? $0.length : ($0.elapsed(now) / 5).rounded(.down) * 5 } ?? 0
        if shownElapsed != value { shownElapsed = value }
    }

    func sleep(now: Date = Date()) {
        guard var session = focus, session.isRunning else { return }
        session.pause(now)
        session.sleeping = true
        focus = session
    }

    func wake() {
        if focus?.sleeping == true { ask(.wake, sound: false) }
    }

    /// For trying it out: jumps to a few seconds before the next check-in, or the end.
    func skipToNextCheckIn(now: Date = Date()) {
        guard var session = focus, session.isRunning else { return }
        let next = session.checkPoints.first { $0 > session.elapsed(now) } ?? session.length
        session.skip(to: next - 3 * Focus.speed, now: now)
        focus = session
        updateShownElapsed(now)
    }

    // MARK: Saving

    func loadFocus(beside tasksFile: URL, now: Date) {
        let file = tasksFile.deletingLastPathComponent().appendingPathComponent("focus.json")
        focusFile = file
        lastChoice = FocusStore.load(file)
        guard let saved = lastChoice.current, tasks.contains(where: { $0.id == saved.taskID && $0.doneAt == nil }) else { return }
        focus = saved
        updateShownElapsed(now)
        if saved.elapsed(now) >= saved.length {
            focus?.pause(now)
            ask(.finished, sound: false)
        } else if saved.sleeping {
            ask(.wake, sound: false)
        }
    }

    func saveFocus() {
        guard let focusFile else { return }
        lastChoice.current = focus
        lastChoice.save(to: focusFile)
    }

    // MARK: Words

    /// Time left, as the header says it.
    var focusStatus: String {
        guard let focus else { return "" }
        if focusPrompt == .finished { return "Done" }
        if !focus.isRunning, shownElapsed < focus.length { return "Paused" }
        let left = focus.length - shownElapsed
        return left >= 3600 ? "\(FocusText.clock(left)) left" : "\(FocusText.span(left, roundingUp: true)) left"
    }

    var focusFraction: Double { focus.map { shownElapsed / $0.length } ?? 0 }
    var focusMarks: [Double] { focus.map { session in session.checkPoints.map { $0 / session.length } } ?? [] }
}
