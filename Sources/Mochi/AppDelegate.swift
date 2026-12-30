import AppKit
import SwiftUI

/// One fixed-size transparent panel that floats above the menu bar.
/// The island is drawn inside it; the panel itself never resizes.
final class IslandPanel: NSPanel {
    static let size = CGSize(width: 500, height: 640)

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

        let env = ProcessInfo.processInfo.environment
        if env["MOCHI_LIVESHOT"] == nil || env["MOCHI_TASKS"] != nil { model.loadTasks(from: TaskFile.standard) }
        if env["MOCHI_LIVESHOT"] == nil { watchers = Watchers(model: model) }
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
        at(10.5) { self.model.items = []; self.model.typing = true }
        at(11.2) {
            print("has keyboard:", self.panel.isKeyWindow)
            for task in ["Send invoice", "Water plants"] { task.forEach { key(String($0)) }; key("\r", code: 36) }
            "Half typ".forEach { key(String($0)) }
        }
        at(11.8) { Snapshot.live(self.panel, to: "\(folder)/live-tasks-typing.png") }
        at(12.0) {
            let top = self.model.islandSize.height - TodayCard.height(tasks: self.model.tasks.count) - MochiModel.frame
            let point = CGPoint(x: 60, y: self.panel.frame.height - top - 34 - TodayCard.rowHeight / 2)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let e = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                              windowNumber: self.panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { self.panel.sendEvent(e) }
            }
        }
        at(12.6) { Snapshot.live(self.panel, to: "\(folder)/live-tasks-ticked.png") }
        at(12.7) { self.model.setTasks(self.model.tasks + (1...7).map { DayTask(title: "Extra task \($0)") }) }
        at(13.4) { Snapshot.live(self.panel, to: "\(folder)/live-tasks-long.png"); key("\u{1b}", code: 53) }
        at(13.8) {
            print("keyboard given back:", !self.panel.isKeyWindow, "| closed field:", !self.model.typing)
            print("tasks:", self.model.orderedTasks.map { "\($0.title)\($0.doneAt == nil ? "" : " (done)")" })
            NSApp.terminate(nil)
        }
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
        model.pointer(inside: inside, now: now)
        model.tick(now: now)
    }
}
