import AppKit
import SwiftUI

/// One fixed-size transparent panel that floats above the menu bar.
/// The island is drawn inside it; the panel itself never resizes.
final class IslandPanel: NSPanel {
    static let size = CGSize(width: 500, height: 700)

    init() {
        super.init(
            contentRect: CGRect(origin: .zero, size: IslandPanel.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
    }

    /// True only while the user is typing a task, so Mochi never takes the keyboard otherwise.
    var takesKeyboard = false
    override var canBecomeKey: Bool { takesKeyboard }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Lets the first click land on a bubble even though the panel is never the key window.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = MochiModel()
    private var panel: IslandPanel!
    private var timer: Timer?
    private var currentScreen: NSScreen?
    private var tickCount = 0
    private var watchers: Watchers?
    private var calendar: CalendarWatcher?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let folder = ProcessInfo.processInfo.environment["MOCHI_SNAPSHOT"] {
            Snapshot.run(into: folder)
            NSApp.terminate(nil)
            return
        }
        Inbox.prepare()
        panel = IslandPanel()
        panel.contentView = FirstMouseHostingView(rootView: IslandView(model: model))
        place(on: screenUnderMouse())
        panel.orderFrontRegardless()
        model.onTyping = { [weak self] in self?.lendKeyboard($0) }
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if self?.model.typing == true { self?.model.leaveField() } }
        }

        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.sleep() }
        }
        workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.wake() }
        }

        let env = ProcessInfo.processInfo.environment
        // Tests stay silent.
        if env["MOCHI_LIVESHOT"] != nil { model.quack = {} }
        if env["MOCHI_LIVESHOT"] == nil || env["MOCHI_TASKS"] != nil { model.loadTasks(from: TaskFile.standard) }
        if env["MOCHI_LIVESHOT"] == nil { watchers = Watchers(model: model) }
        // Tests with a throwaway task list never ask for the real calendar.
        if env["MOCHI_CALENDAR"] != nil || (env["MOCHI_LIVESHOT"] == nil && env["MOCHI_TASKS"] == nil) {
            calendar = CalendarWatcher(model: model)
        }
        if let s = env["MOCHI_NAG_DELAY"], let v = Double(s) { model.nagDelay = v }
        if let folder = env["MOCHI_LIVESHOT"] { photographLive(into: folder) }
        if env["MOCHI_DEMO"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.model.addTest(.claudeWaiting) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { self.model.addTest(.chromeTab) }
        }
    }

    /// Opens the island the way it opens in real use, twice empty and once with alerts, and
    /// photographs the real window each time, both while it opens and after it settles.
    private func photographLive(into folder: String) {
        let model = self.model, panel = self.panel!
        func at(_ delay: Double, _ action: @escaping @MainActor () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { MainActor.assumeIsolated(action) }
        }
        for (i, name) in ["clear-1", "clear-2", "waiting"].enumerated() {
            let start = 1 + Double(i) * 3.5
            at(start) {
                if name == "waiting" { [.claudeWaiting, .chromeTab, .claudeFinished].forEach(self.model.addTest) }
                self.model.present(for: 2)
            }
            at(start + 0.3) { Snapshot.live(self.panel, to: "\(folder)/live-\(name)-opening.png") }
            at(start + 1.7) { Snapshot.live(self.panel, to: "\(folder)/live-\(name)-open.png") }
        }
        guard ProcessInfo.processInfo.environment["MOCHI_TASKS"] != nil else { at(10.5) { NSApp.terminate(nil) }; return }

        // Types two tasks and ticks the first with real key and mouse events.
        func key(_ text: String, code: UInt16 = 0) {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                if let e = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                            windowNumber: panel.windowNumber, context: nil, characters: text,
                                            charactersIgnoringModifiers: text, isARepeat: false, keyCode: code) { panel.sendEvent(e) }
            }
        }
        func click(_ x: CGFloat, fromTop: CGFloat) {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let e = NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: panel.frame.height - fromTop), modifierFlags: [],
                                              timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                                              context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { panel.sendEvent(e) }
            }
        }
        at(10.5) { self.model.items = []; self.model.typing = true }
        at(11.2) {
            print("has keyboard:", self.panel.isKeyWindow)
            for task in ["Send invoice", "Water plants"] { task.forEach { key(String($0)) }; key("\r", code: 36) }
            "Half typ".forEach { key(String($0)) }
        }
        at(11.8) { Snapshot.live(self.panel, to: "\(folder)/live-tasks-typing.png") }
        at(12.0) {
            let top = self.model.metrics.menuBarHeight + MochiModel.gardenHeight + MochiModel.frame
            click(60, fromTop: top + Notepad.topPad + Notepad.headingHeight + Notepad.rowHeight / 2)
        }
        at(12.6) { Snapshot.live(self.panel, to: "\(folder)/live-tasks-ticked.png") }
        // A full notepad: more alerts and more tasks than fit.
        at(12.7) {
            self.model.setTasks(self.model.tasks + (1...7).map { DayTask(title: "Extra task \($0)") })
            [.claudeWaiting, .chromeTab, .claudeFinished, .grokReply, .duetMessage].forEach(self.model.addTest)
        }
        at(13.4) { Snapshot.live(self.panel, to: "\(folder)/live-tasks-long.png"); key("\u{1b}", code: 53) }
        at(13.8) {
            print("keyboard given back:", !self.panel.isKeyWindow, "| closed field:", !self.model.typing)
            print("tasks:", self.model.orderedTasks.map { "\($0.title)\($0.doneAt == nil ? "" : " (done)")" })
        }

        // Clicks the bubble's buttons, then the bubble itself. The test alert leads nowhere.
        func fresh() {
            model.items = [AttentionItem(source: .claude, title: "Claude needs your answer", detail: "Click test", target: .none)]
            model.present(for: 3)
        }
        func buttons() -> CGFloat { model.metrics.menuBarHeight + 77 }
        at(14.0) { fresh() }
        at(14.8) { click(367, fromTop: buttons()); print("Dismiss button:", self.model.items.isEmpty ? "works" : "FAILED") }
        at(15.2) { fresh() }
        at(16.0) { click(275, fromTop: buttons()); print("Snooze button:", self.model.items.first?.snoozedUntil != nil ? "works" : "FAILED") }
        at(16.4) { fresh() }
        at(17.2) { click(189, fromTop: buttons()); print("Open button:", self.model.items.isEmpty ? "works" : "FAILED") }
        at(17.6) { fresh() }
        at(18.4) { click(300, fromTop: self.model.metrics.menuBarHeight + 34); print("Clicking the bubble:", self.model.items.isEmpty ? "works" : "FAILED") }

        // A focus session from the play button to the tick, with real clicks.
        let work = DayTask(title: "Landing page")
        func menu() -> CGFloat { model.metrics.menuBarHeight }
        func card() -> CGFloat { menu() + MochiModel.gardenHeight + MochiModel.frame }
        func row() -> CGFloat { card() + Notepad.topPad + Notepad.headingHeight + Notepad.rowHeight / 2 }
        func say(_ what: String, _ ok: Bool) { print("\(what):", ok ? "works" : "FAILED (mouse on Mochi: \(model.hovered), running: \(String(describing: model.focus?.isRunning)), asking: \(String(describing: model.focusPrompt)))") }
        func photo(_ name: String) { Snapshot.live(panel, to: "\(folder)/live-\(name).png") }
        at(19.0) { model.items = []; model.setTasks([work]); model.keepOpen = true; model.hoveredTask = work.id }
        at(19.8) { click(431, fromTop: row()); say("Play button", model.setup != nil) }
        at(20.6) { click(289, fromTop: card() + 62); click(247, fromTop: card() + 98) }
        at(21.0) { photo("focus-setup"); say("Picking 4 h, every hour", model.setup?.length == 14400 && model.setup?.checkIn == .hourly) }
        at(21.2) { click(141, fromTop: card() + 134); say("Start", model.focus?.isRunning == true) }
        at(21.5) { model.keepOpen = false; model.presentUntil = .distantPast }
        at(23.0) { photo("focus-closed"); say("Closes with the grass bar", !model.expanded && model.collapsedSize.height == menu() + 8) }
        at(23.2) { model.skipToNextCheckIn() }
        at(27.2) { photo("focus-checkin"); say("Check-in pops out", model.focusPrompt == .checkIn(3600) && model.expanded) }
        at(27.4) { click(203, fromTop: menu() + 77); say("Still on it", model.focusPrompt == nil) }
        at(27.8) { model.keepOpen = true }
        at(28.6) { click(192, fromTop: menu() + 77); say("Pause", model.focus?.isRunning == false) }
        at(29.4) { photo("focus-paused"); model.hoveredTask = work.id; click(431, fromTop: row()); say("Resume from the task", model.focus?.isRunning == true) }
        at(30.2) { click(328, fromTop: menu() + 77); say("Finish", model.focusPrompt == .finished) }
        at(31.0) { photo("focus-done"); click(202, fromTop: menu() + 77); say("Tick it off", model.focus == nil && model.openTasks == 0) }

        // A calendar block becomes a focus session, and a meeting pauses it. All events are made up.
        func made(_ title: String, _ from: TimeInterval, _ to: TimeInterval, guests: Bool = false) -> DayEvent {
            DayEvent(id: title, title: title, start: Date() + from, end: Date() + to, guests: guests)
        }
        at(31.6) { model.keepOpen = false; model.presentUntil = .distantPast; model.setTasks([]) }
        at(32.8) { model.setEvents([made("Sketch ideas", 480, 4080), made("Team call", 1200, 3000, guests: true)]) }
        at(33.8) { photo("event-soon"); say("Event pops out", model.expanded && model.headlineItem?.title == "Sketch ideas") }
        at(34.0) { model.keepOpen = true }
        at(34.8) { photo("event-list"); click(203, fromTop: menu() + 77); say("Focus on it", model.setup?.length == 3600 && model.setup?.newTask != nil) }
        at(35.6) { photo("event-setup"); click(141, fromTop: card() + 134); say("Block joins the list", model.focusTask?.title == "Sketch ideas") }
        at(36.0) { model.setEvents([made("Team call", -1, 1800, guests: true)]) }
        at(36.8) { photo("event-meeting"); say("Meeting pauses the focus", model.focus?.isRunning == false && model.headlineItem?.title == "Team call") }
        at(37.0) { click(187, fromTop: menu() + 77); say("Got it", model.items.isEmpty) }
        at(37.4) { NSApp.terminate(nil) }
    }

    private func lendKeyboard(_ lend: Bool) {
        panel.takesKeyboard = lend
        if lend {
            panel.makeKey()
        } else if panel.isKeyWindow {
            // Hiding for an instant is how a panel hands the keyboard back to the app in front.
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }
    }

    private func screenUnderMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
    }

    private func place(on screen: NSScreen?) {
        guard let screen else { return }
        currentScreen = screen
        let size = IslandPanel.size
        let frame = CGRect(
            x: screen.frame.midX - size.width / 2,
            y: screen.frame.maxY - size.height,
            width: size.width,
            height: size.height
        )
        panel.setFrame(frame, display: true)
        let metrics = IslandMetrics.from(screen)
        if model.metrics != metrics { model.metrics = metrics }
    }

    private func tick() {
        let now = Date()
        if !model.typing, let screen = screenUnderMouse(), screen != currentScreen || screen.frame.maxY != panel.frame.maxY {
            place(on: screen)
        }

        // Where the island currently is, in screen coordinates.
        let size = model.islandSize
        let rect = CGRect(
            x: panel.frame.midX - size.width / 2,
            y: panel.frame.maxY - size.height,
            width: size.width,
            height: size.height
        ).insetBy(dx: -3, dy: -3)
        let inside = rect.contains(NSEvent.mouseLocation)

        // Clicks pass straight through the transparent part of the panel.
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }

        tickCount += 1
        if tickCount % 5 == 0 { Inbox.drain(into: model) }

        watchers?.tick(now: now)
        calendar?.tick(now: now)
        model.pointer(inside: inside, now: now)
        model.tick(now: now)
    }
}
