import SwiftUI

/// Hand-drawn shape helpers. Every shape takes a seed; changing the seed redraws
/// the same shape with slightly different wobble, which gives the "boiling line" look.
enum Doodle {
    static let ink = Color(red: 0.23, green: 0.16, blue: 0.10)
    static let cream = Color(red: 1.0, green: 0.97, blue: 0.89)
    static let yellow = Color(red: 1.0, green: 0.84, blue: 0.30)
    static let yellowShade = Color(red: 0.97, green: 0.72, blue: 0.20)
    static let orange = Color(red: 0.98, green: 0.56, blue: 0.20)
    static let blush = Color(red: 1.0, green: 0.55, blue: 0.55)

    static func font(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "ChalkboardSE-Bold" : "ChalkboardSE-Regular", size: size)
    }

    /// Deterministic pseudo-random value in -1...1.
    static func rnd(_ seed: Int, _ i: Int) -> CGFloat {
        var x = UInt64(bitPattern: Int64((seed &* 73_856_093) ^ (i &* 19_349_663)))
        x ^= x >> 33
        x = x &* 0xff51_afd7_ed55_8ccd
        x ^= x >> 33
        x = x &* 0xc4ce_b9fe_1a85_ec53
        x ^= x >> 33
        return CGFloat(x % 10_000) / 10_000 * 2 - 1
    }

    /// Smooth closed curve through the midpoints of the given points.
    static func smooth(_ pts: [CGPoint]) -> Path {
        var path = Path()
        guard pts.count > 2 else { return path }
        func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        path.move(to: mid(pts[pts.count - 1], pts[0]))
        for i in 0..<pts.count {
            path.addQuadCurve(to: mid(pts[i], pts[(i + 1) % pts.count]), control: pts[i])
        }
        path.closeSubpath()
        return path
    }

    static func jitter(_ pts: [CGPoint], seed: Int, wobble: CGFloat) -> [CGPoint] {
        pts.enumerated().map { i, p in
            CGPoint(x: p.x + rnd(seed, i * 2) * wobble, y: p.y + rnd(seed, i * 2 + 1) * wobble)
        }
    }

    /// Wobbly ellipse.
    static func blob(_ rect: CGRect, seed: Int, wobble: CGFloat, points n: Int = 12) -> Path {
        var pts: [CGPoint] = []
        for i in 0..<n {
            let a = CGFloat(i) / CGFloat(n) * 2 * .pi
            // The quad-through-midpoints smoothing shrinks the shape a little, so push points out.
            pts.append(CGPoint(
                x: rect.midX + cos(a) * rect.width / 2 * 1.04,
                y: rect.midY + sin(a) * rect.height / 2 * 1.04
            ))
        }
        return smooth(jitter(pts, seed: seed, wobble: wobble))
    }

    /// Wobbly rounded rectangle.
    static func roundedRect(_ rect: CGRect, radius: CGFloat, seed: Int, wobble: CGFloat) -> Path {
        let r = min(radius, rect.width / 2, rect.height / 2)
        var pts: [CGPoint] = []

        func arc(_ cx: CGFloat, _ cy: CGFloat, _ start: CGFloat) {
            for k in 0...2 {
                let a = (start + CGFloat(k) * 45) * .pi / 180
                pts.append(CGPoint(x: cx + cos(a) * r, y: cy + sin(a) * r))
            }
        }
        func edge(_ from: CGPoint, _ to: CGPoint) {
            let length = hypot(to.x - from.x, to.y - from.y)
            let steps = Int(length / 42)
            guard steps > 0 else { return }
            for k in 1...steps {
                let t = CGFloat(k) / CGFloat(steps + 1)
                pts.append(CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t))
            }
        }

        arc(rect.minX + r, rect.minY + r, 180)
        edge(CGPoint(x: rect.minX + r, y: rect.minY), CGPoint(x: rect.maxX - r, y: rect.minY))
        arc(rect.maxX - r, rect.minY + r, 270)
        edge(CGPoint(x: rect.maxX, y: rect.minY + r), CGPoint(x: rect.maxX, y: rect.maxY - r))
        arc(rect.maxX - r, rect.maxY - r, 0)
        edge(CGPoint(x: rect.maxX - r, y: rect.maxY), CGPoint(x: rect.minX + r, y: rect.maxY))
        arc(rect.minX + r, rect.maxY - r, 90)
        edge(CGPoint(x: rect.minX, y: rect.maxY - r), CGPoint(x: rect.minX, y: rect.minY + r))

        return smooth(jitter(pts, seed: seed, wobble: wobble))
    }
}

struct WobblyRect: Shape {
    var seed: Int
    var radius: CGFloat = 16
    var wobble: CGFloat = 1.3

    func path(in rect: CGRect) -> Path {
        Doodle.roundedRect(rect.insetBy(dx: 2, dy: 2), radius: radius, seed: seed, wobble: wobble)
    }
}

struct WobblyBlob: Shape {
    var seed: Int
    var wobble: CGFloat = 1.0

    func path(in rect: CGRect) -> Path {
        Doodle.blob(rect.insetBy(dx: 1.5, dy: 1.5), seed: seed, wobble: wobble)
    }
}
