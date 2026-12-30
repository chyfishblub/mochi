import AppKit
import SwiftUI

/// Renders the island to PNG files without showing a window, for checking the look.
/// Run with MOCHI_SNAPSHOT=<folder>.
@MainActor
enum Snapshot {
    static func run(into folder: String) {
        let notch = IslandMetrics(menuBarHeight: 32, notchWidth: 185, hasNotch: true)
        let plain = IslandMetrics(menuBarHeight: 25, notchWidth: 0, hasNotch: false)

        func shot(_ name: String, metrics: IslandMetrics, tests: [TestAlert], hovered: Bool, nagging: Bool = false, over: Int? = nil, tasks: [DayTask] = []) {
            let model = MochiModel()
            model.metrics = metrics
            model.setTasks(tasks)
            tests.forEach { model.addTest($0) }
            model.presenting = false
            model.hovered = hovered
            model.nagging = nagging
            if nagging, !model.items.isEmpty { model.items[0].lastNagAt = Date() }
            if let over { model.hoveredItem = model.items[over].id }
            let view = IslandView(model: model)
                .frame(width: IslandPanel.size.width, height: model.islandSize.height + 24)
                .background(Color(red: 0.55, green: 0.68, blue: 0.80))
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                  let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
                print("failed \(name)"); return
            }
            try? png.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
        }

        shot("1-peek-idle", metrics: notch, tests: [], hovered: false)
        shot("2-peek-waiting", metrics: notch, tests: [.claudeWaiting, .chromeTab], hovered: false, nagging: true)
        shot("3-open", metrics: notch, tests: [.claudeWaiting, .chromeTab, .grokReply], hovered: true)
        shot("4-open-clear", metrics: notch, tests: [], hovered: true)
        shot("7-open-full", metrics: notch, tests: [.claudeWaiting, .claudeError, .chromeTab, .grokReply, .claudeFinished], hovered: true)
        shot("8-hover", metrics: notch, tests: [.claudeWaiting, .claudeError], hovered: true, over: 1)
        shot("9-nagging", metrics: notch, tests: [.claudeWaiting], hovered: true, nagging: true)
        shot("10-duet", metrics: notch, tests: [.chromeTab, .grokReply, .duetMessage], hovered: true)
        let day: TimeInterval = 86_400
        shot("11-today", metrics: notch, tests: [.claudeWaiting], hovered: true, tasks: [
            DayTask(title: "Send the brand book to print", addedAt: Date() - 2 * day),
            DayTask(title: "Reply to the workshop group", addedAt: Date() - day),
            DayTask(title: "Sketch three landing page ideas"),
            DayTask(title: "Water the plants", doneAt: Date()),
        ])
        shot("5-external-peek", metrics: plain, tests: [.claudeFinished], hovered: false)
        shot("6-external-open", metrics: plain, tests: [.claudeError], hovered: true, nagging: true)
    }

    /// Photographs the real window as macOS composites it. The drawings above can differ from it.
    /// Run with MOCHI_LIVESHOT=<folder>; needs no screen recording permission for our own window.
    static func live(_ window: NSWindow, to file: String) {
        // Looked up by name because newer SDKs hide the function from Swift.
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"),
              let image = unsafeBitCast(symbol, to: Capture.self)(.null, 1 << 3, UInt32(window.windowNumber), 1)?.takeRetainedValue(),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            print("live capture failed"); return
        }
        try? png.write(to: URL(fileURLWithPath: file))
    }
}
