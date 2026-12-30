import SwiftUI

/// Grass that grows as the session goes, with a flower at each check-in.
struct GrowBar: View {
    let fraction: Double
    let marks: [Double]

    private static let ground = Color(red: 0.2, green: 0.19, blue: 0.23)
    private static let grass = Color(red: 0.55, green: 0.75, blue: 0.47)
    private static let grassDark = Color(red: 0.35, green: 0.55, blue: 0.29)
    private static let grey = Color(red: 0.42, green: 0.40, blue: 0.47)
    private static let sun = Color(red: 1.0, green: 0.83, blue: 0.37)

    var body: some View {
        Canvas { context, size in
            func fill(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: Color) {
                context.fill(Path(CGRect(x: x, y: y, width: width, height: height)), with: .color(color))
            }
            let top = size.height - 6
            let grown = (size.width * fraction / 2).rounded() * 2
            fill(0, top, size.width, 5, Self.ground)
            fill(0, top, grown, 5, Self.grass)
            fill(0, top + 3, grown, 2, Self.grassDark)
            for x in stride(from: CGFloat(3), to: max(3, grown - 2), by: 8) { fill(x, top - 2, 2, 2, Self.grass) }
            for mark in marks {
                let reached = mark <= fraction
                let x = (size.width * mark / 2).rounded() * 2 - 3, y = top - 2
                let petals = reached ? Sprites.lilac : Self.grey
                for (column, row) in [(1, 0), (0, 1), (2, 1), (1, 2)] {
                    fill(x + CGFloat(column * 2), y + CGFloat(row * 2), 2, 2, petals)
                }
                fill(x + 2, y + 2, 2, 2, reached ? Self.sun : Self.grey)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A pixel play or pause sign.
struct PlayIcon: View {
    var paused = false

    var body: some View {
        Canvas { context, _ in
            let bars: [CGRect] = paused
                ? [CGRect(x: 0, y: 0, width: 3, height: 10), CGRect(x: 5, y: 0, width: 3, height: 10)]
                : [CGRect(x: 0, y: 0, width: 2, height: 10), CGRect(x: 2, y: 2, width: 3, height: 6), CGRect(x: 5, y: 4, width: 3, height: 2)]
            for bar in bars { context.fill(Path(bar), with: .color(Sprites.plum)) }
        }
        .frame(width: 8, height: 10)
    }
}

/// Picking how long and how often to check in. Takes the notepad's place until Start or Cancel.
struct SetupCard: View {
    @ObservedObject var model: MochiModel
    let setup: FocusSetup

    static func height(custom: Bool) -> CGFloat { custom ? 204 : 168 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            row("Task") {
                Text(model.setupTask?.title ?? "")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Sprites.plum)
                    .lineLimit(1)
            }
            row("How long") {
                ForEach(FocusSetup.presets, id: \.0) { name, seconds in
                    PixelButton(title: name, primary: !setup.custom && setup.length == seconds) {
                        model.setup?.length = seconds
                        model.setup?.custom = false
                    }
                }
                PixelButton(title: "Other", primary: setup.custom) { model.setup?.custom = true }
            }
            if setup.custom {
                row("") {
                    PixelButton(title: "−") { model.setup?.length = max(300, setup.length - step(below: setup.length)) }
                    Text(FocusText.span(setup.length))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Sprites.plum)
                        .frame(width: 96)
                    PixelButton(title: "+") { model.setup?.length = min(8 * 3600, setup.length + step(below: setup.length + 1)) }
                }
            }
            row("Check in") {
                ForEach(Focus.CheckIn.allCases, id: \.self) { choice in
                    PixelButton(title: choice.label, primary: setup.checkIn == choice) { model.setup?.checkIn = choice }
                }
            }
            row("") {
                PixelButton(title: "Start", primary: true) { model.startFocus() }
                PixelButton(title: "Cancel") { model.setup = nil }
            }
        }
        .padding(.leading, 16)
        .padding(.top, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(BubbleBox())
    }

    /// Five minute steps under an hour, fifteen above.
    private func step(below length: TimeInterval) -> TimeInterval { length <= 3600 ? 300 : 900 }

    private func row(_ name: String, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 6) {
            Text(name)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Sprites.plum)
                .frame(width: 68, alignment: .leading)
            content()
        }
        .frame(height: 24)
    }
}
