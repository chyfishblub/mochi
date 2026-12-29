import AppKit
import SwiftUI

/// Mochi's actions, in the row order of Resources/mochi.png (see design/export_sprites.py).
enum Pose: Int {
    case idle, blink, walk, alert, quack, flap, deliver, happy, done, worry, sleep, bath
}

/// Faces for peeking out of the notch, in the column order of Resources/peek.png.
enum Face: Int {
    case open, blink, left, right, alert, nap

    /// Mostly still: a blink every few seconds, a look around now and then, and a short nap
    /// every five minutes when nothing is waiting.
    static func at(_ date: Date, waiting: Bool, restless: Bool) -> Face {
        let t = date.timeIntervalSinceReferenceDate
        if restless { return Int(t / 0.25) % 2 == 0 ? .alert : .open }
        if !waiting, t.truncatingRemainder(dividingBy: 300) > 285 { return .nap }
        if t.truncatingRemainder(dividingBy: 4.5) < 0.25 { return .blink }
        switch t.truncatingRemainder(dividingBy: 40) {
        case 20..<21.5: return .left
        case 21.5..<23: return .right
        default: return .open
        }
    }
}

@MainActor
enum Sprites {
    static let ink = Color(red: 0.11, green: 0.09, blue: 0.15)
    static let plum = Color(red: 0.27, green: 0.19, blue: 0.35)
    static let plumSoft = Color(red: 0.43, green: 0.35, blue: 0.51)
    static let cream = Color(red: 1.0, green: 0.98, blue: 0.93)
    static let lilac = Color(red: 0.85, green: 0.65, blue: 0.92)
    static let lilacPale = Color(red: 0.93, green: 0.85, blue: 0.97)

    static let meadow = load("meadow")
    private static let body = load("mochi")
    private static let peek = load("peek")
    private static let flowers = load("flowers")
    private static var cache: [String: CGImage] = [:]

    static func body(_ pose: Pose, frame: Int) -> CGImage? { cell(body, "b", 40, frame, pose.rawValue) }
    static func face(_ face: Face) -> CGImage? { cell(peek, "p", 24, face.rawValue, 0) }
    static func flower(_ source: Source, _ kind: Kind) -> CGImage? { cell(flowers, "f", 17, kind.rawValue, source.rawValue) }

    private static func load(_ name: String) -> CGImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func cell(_ sheet: CGImage?, _ id: String, _ size: Int, _ column: Int, _ row: Int) -> CGImage? {
        let key = "\(id)\(column),\(row)"
        if let hit = cache[key] { return hit }
        let image = sheet?.cropping(to: CGRect(x: column * size, y: row * size, width: size, height: size))
        cache[key] = image
        return image
    }
}

/// Draws a sprite with hard pixel edges, `scale` points per pixel.
struct PixelImage: View {
    let image: CGImage?
    let scale: CGFloat

    var body: some View {
        if let image {
            Image(decorative: image, scale: 1)
                .interpolation(.none)
                .resizable()
                .frame(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        }
    }
}

/// A rectangle with stair-stepped corners. `steps` is how many units each row of the corner is cut in.
struct PixelRect: Shape {
    var unit: CGFloat = 2
    var steps: [CGFloat] = [3, 1, 1]
    var roundTop = true

    func path(in r: CGRect) -> Path {
        // One corner as offsets from its tip, walking from the side edge to the top edge.
        var corner: [CGPoint] = []
        var x: CGFloat = 0
        for i in stride(from: steps.count - 1, through: 0, by: -1) {
            let y = CGFloat(i + 1) * unit
            corner.append(CGPoint(x: x, y: y))
            x = steps[i] * unit
            corner.append(CGPoint(x: x, y: y))
        }
        corner.append(CGPoint(x: x, y: 0))
        let top = roundTop ? corner : [.zero]

        var points = top.map { CGPoint(x: r.minX + $0.x, y: r.minY + $0.y) }
        points += top.reversed().map { CGPoint(x: r.maxX - $0.x, y: r.minY + $0.y) }
        points += corner.map { CGPoint(x: r.maxX - $0.x, y: r.maxY - $0.y) }
        points += corner.reversed().map { CGPoint(x: r.minX + $0.x, y: r.maxY - $0.y) }
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }
}

/// Mochi, playing the two frames of its current action.
struct MochiSprite: View {
    let pose: Pose
    var scale: CGFloat = 3

    var body: some View {
        let beat = pose == .flap ? 0.17 : 0.45
        TimelineView(.periodic(from: .now, by: beat)) { timeline in
            let frame = Int(timeline.date.timeIntervalSinceReferenceDate / beat) % 2
            PixelImage(image: Sprites.body(pose, frame: frame), scale: scale)
        }
    }
}
