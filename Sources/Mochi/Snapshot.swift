import AppKit
import SwiftUI

/// Renders the island to PNG files without showing a window, for checking the look.
/// Run with MOCHI_SNAPSHOT=<folder>.
@MainActor
enum Snapshot {
    static func run(into folder: String) {
        let notch = IslandMetrics(menuBarHeight: 32, notchWidth: 185, hasNotch: true)
        let plain = IslandMetrics(menuBarHeight: 25, notchWidth: 0, hasNotch: false)

        func shot(_ name: String, metrics: IslandMetrics, tests: [TestAlert], hovered: Bool, nagging: Bool = false) {
            let model = MochiModel()
            model.metrics = metrics
            tests.forEach { model.addTest($0) }
            model.presenting = false
            model.hovered = hovered
            model.nagging = nagging
            if nagging, !model.items.isEmpty { model.items[0].lastNagAt = Date() }
            let view = IslandView(model: model)
                .frame(width: IslandPanel.size.width, height: 300)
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
        shot("5-external-peek", metrics: plain, tests: [.claudeFinished], hovered: false)
        shot("6-external-open", metrics: plain, tests: [.claudeError], hovered: true, nagging: true)
    }
}
