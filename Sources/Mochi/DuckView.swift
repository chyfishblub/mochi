import SwiftUI

/// Mochi's whole body, side view, facing right toward the bubbles.
struct DuckView: View {
    var size: CGFloat
    /// Nagging: bounces, flaps and quacks.
    var excited: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: excited ? 1.0 / 30 : 1.0 / 12)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, canvasSize in
                draw(&context, canvasSize.width, t)
            }
        }
        .frame(width: size, height: size)
    }

    private func draw(_ context: inout GraphicsContext, _ s: CGFloat, _ t: Double) {
        let seed = Int(t / 0.17)
        let lineWidth = max(1.5, s * 0.034)
        let wobble = s * 0.011
        let stroke = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)

        let bob: CGFloat = excited ? -abs(sin(t * 9)) * s * 0.10 : sin(t * 2) * s * 0.012
        var g = context
        g.translateBy(x: 0, y: bob)

        func rect(_ cx: CGFloat, _ cy: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: (cx - w / 2) * s, y: (cy - h / 2) * s, width: w * s, height: h * s)
        }
        func part(_ path: Path, _ color: Color) {
            g.fill(path, with: .color(color))
            g.stroke(path, with: .color(Doodle.ink), style: stroke)
        }
        func blob(_ r: CGRect, _ k: Int) -> Path {
            Doodle.blob(r, seed: seed &* 31 &+ k, wobble: wobble)
        }

        // Feet stay on the ground while the body bounces.
        var ground = context
        for (i, x) in [CGFloat(0.36), 0.55].enumerated() {
            let foot = Doodle.blob(rect(x, 0.935, 0.15, 0.07), seed: seed &* 31 &+ 90 &+ i, wobble: wobble)
            ground.fill(foot, with: .color(Doodle.orange))
            ground.stroke(foot, with: .color(Doodle.ink), style: stroke)
        }

        // Tail
        part(blob(rect(0.13, 0.56, 0.18, 0.16), 1), Doodle.yellow)
        // Body
        part(blob(rect(0.44, 0.68, 0.70, 0.46), 2), Doodle.yellow)

        // Wing, flapping when excited
        let wingRect = rect(0.40, 0.68, 0.34, 0.22)
        let flap: CGFloat = excited ? sin(t * 22) * 0.55 - 0.35 : sin(t * 2) * 0.04
        let pivot = CGPoint(x: wingRect.maxX - wingRect.width * 0.15, y: wingRect.midY)
        let transform = CGAffineTransform(translationX: pivot.x, y: pivot.y)
            .rotated(by: flap)
            .translatedBy(x: -pivot.x, y: -pivot.y)
        part(blob(wingRect, 3).applying(transform), Doodle.yellowShade)

        // Head
        part(blob(rect(0.62, 0.34, 0.46, 0.44), 4), Doodle.yellow)

        // Beak, opening and closing when excited
        let open: CGFloat = excited ? (sin(t * 14) + 1) / 2 * 0.05 : 0
        part(blob(rect(0.875, 0.375 + open, 0.20, 0.085), 6), Doodle.orange)
        part(blob(rect(0.885, 0.345 - open * 0.4, 0.23, 0.10), 5), Doodle.orange)

        // Blush
        g.fill(blob(rect(0.60, 0.44, 0.12, 0.07), 7), with: .color(Doodle.blush.opacity(0.75)))

        // Eye
        let blinking = !excited && t.truncatingRemainder(dividingBy: 4.2) < 0.14
        if blinking {
            var lid = Path()
            lid.move(to: CGPoint(x: 0.655 * s, y: 0.30 * s))
            lid.addLine(to: CGPoint(x: 0.735 * s, y: 0.30 * s))
            g.stroke(lid, with: .color(Doodle.ink), style: stroke)
        } else {
            let eye: CGFloat = excited ? 0.085 : 0.065
            g.fill(Path(ellipseIn: rect(0.695, 0.29, eye, eye)), with: .color(Doodle.ink))
            g.fill(Path(ellipseIn: rect(0.705, 0.275, eye * 0.32, eye * 0.32)), with: .color(.white))
        }
    }
}

/// Just Mochi's face from the front, for peeking out of the notch.
struct PeekDuck: View {
    var size: CGFloat
    /// Something has been ignored long enough to nag about: bob up and down.
    var restless: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: restless ? 1.0 / 30 : 1.0 / 10)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, canvasSize in
                draw(&context, canvasSize.width, t)
            }
        }
        .frame(width: size, height: size)
    }

    private func draw(_ context: inout GraphicsContext, _ s: CGFloat, _ t: Double) {
        let seed = Int(t / 0.2)
        let stroke = StrokeStyle(lineWidth: max(1.2, s * 0.05), lineCap: .round, lineJoin: .round)
        var g = context
        let bob: CGFloat = restless ? -abs(sin(t * 7)) * s * 0.16 : sin(t * 1.6) * s * 0.02
        g.translateBy(x: 0, y: bob)

        func rect(_ cx: CGFloat, _ cy: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: (cx - w / 2) * s, y: (cy - h / 2) * s, width: w * s, height: h * s)
        }

        let head = Doodle.blob(rect(0.5, 0.52, 0.84, 0.80), seed: seed, wobble: s * 0.014)
        g.fill(head, with: .color(Doodle.yellow))

        let blinking = t.truncatingRemainder(dividingBy: 3.7) < 0.14
        for x in [CGFloat(0.32), 0.68] {
            if blinking {
                var lid = Path()
                lid.move(to: CGPoint(x: (x - 0.06) * s, y: 0.42 * s))
                lid.addLine(to: CGPoint(x: (x + 0.06) * s, y: 0.42 * s))
                g.stroke(lid, with: .color(Doodle.ink), style: stroke)
            } else {
                g.fill(Path(ellipseIn: rect(x, 0.42, 0.13, 0.13)), with: .color(Doodle.ink))
                g.fill(Path(ellipseIn: rect(x + 0.02, 0.395, 0.045, 0.045)), with: .color(.white))
            }
        }

        let beak = Doodle.blob(rect(0.5, 0.60, 0.34, 0.17), seed: seed &+ 5, wobble: s * 0.01)
        g.fill(beak, with: .color(Doodle.orange))
        g.stroke(beak, with: .color(Doodle.ink), style: stroke)

        for x in [CGFloat(0.20), 0.80] {
            g.fill(Path(ellipseIn: rect(x, 0.58, 0.14, 0.08)), with: .color(Doodle.blush.opacity(0.7)))
        }
    }
}
