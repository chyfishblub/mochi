import SwiftUI

struct IslandView: View {
    @ObservedObject var model: MochiModel

    private let spring = Animation.spring(response: 0.42, dampingFraction: 0.8)

    var body: some View {
        let expanded = model.expanded
        let size = model.islandSize
        let shape = PixelRect(unit: expanded ? 3 : 2, steps: expanded ? [5, 3, 2, 1, 1] : [3, 1, 1], roundTop: false)

        ZStack(alignment: .top) {
            shape.fill(.black)
            if expanded {
                expandedContent
                    .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
            } else {
                collapsedContent
                    .transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .animation(spring, value: expanded)
        .animation(spring, value: model.visibleItems.count)
        .animation(spring, value: model.tasks)
        .animation(spring, value: model.showsTasks)
        .animation(spring, value: model.metrics)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: Closed: Mochi peeks out beside the notch

    private var collapsedContent: some View {
        let m = model.metrics
        let count = model.visibleItems.count
        // Whole or half points keep the pixels crisp.
        let scale: CGFloat = m.menuBarHeight >= 32 ? 1.5 : 1

        return HStack(spacing: 0) {
            ZStack {
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(Sprites.plum)
                        .frame(width: 22, height: 18)
                        .background(PixelRect(unit: 2, steps: [2, 1]).fill(Sprites.lilac))
                        .transition(.scale)
                }
            }
            .frame(width: MochiModel.wing)

            Color.clear.frame(width: m.hasNotch ? m.notchWidth : 6)

            PixelImage(image: Sprites.face(model.face), scale: scale)
                .frame(width: MochiModel.wing, height: m.menuBarHeight, alignment: .bottom)
                .contentShape(Rectangle())
                .contextMenu { mochiMenu }
        }
        .frame(height: m.menuBarHeight)
    }

    // MARK: Open: a little meadow with everything that is waiting

    private var expandedContent: some View {
        let m = model.metrics
        let items = model.visibleItems
        // Newest at the bottom, right beside Mochi, like a chat.
        let shown = Array(items.prefix(MochiModel.maxRows).reversed())

        return VStack(spacing: 0) {
            HStack {
                Text("Mochi says…")
                Spacer()
                Text(status(waiting: items.count))
                    .foregroundStyle(Sprites.lilac)
            }
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundStyle(Sprites.cream)
            .padding(.horizontal, 18)
            .frame(height: m.menuBarHeight)

            ZStack(alignment: .bottomLeading) {
                Meadow()

                MochiSprite(pose: model.pose)
                    .padding(.leading, 2)
                    .padding(.bottom, 5)
                    .contextMenu { mochiMenu }

                VStack(spacing: MochiModel.rowSpacing) {
                    if items.isEmpty {
                        EmptyBubble()
                    } else {
                        if items.count > shown.count {
                            Text("+ \(items.count - shown.count) older")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(Sprites.plum)
                                .frame(height: 13)
                        }
                        ForEach(shown) { item in
                            BubbleRow(item: item, hasTail: item.id == shown.last?.id, model: model)
                                .transition(.scale(scale: 0.7, anchor: .leading).combined(with: .opacity))
                        }
                    }
                }
                .frame(maxHeight: .infinity)
                .padding(.leading, 126)
                .padding(.trailing, MochiModel.padding)
            }
            .padding(.horizontal, MochiModel.frame)
            .padding(.bottom, MochiModel.frame)

            if model.showsTasks {
                TodayCard(model: model)
                    .padding(.horizontal, MochiModel.frame)
                    .padding(.bottom, MochiModel.frame)
                    .transition(.opacity)
            }
        }
    }

    private func status(waiting: Int) -> String {
        var parts: [String] = []
        if waiting > 0 { parts.append("\(waiting) waiting") }
        if model.openTasks > 0 { parts.append("\(model.openTasks) to do") }
        return parts.isEmpty ? "All clear" : parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var mochiMenu: some View {
        Button("Test: Claude needs an answer") { model.addTest(.claudeWaiting) }
        Button("Test: Claude finished") { model.addTest(.claudeFinished) }
        Button("Test: Claude hit a problem") { model.addTest(.claudeError) }
        Button("Test: Chrome tab") { model.addTest(.chromeTab) }
        Button("Test: Grok replied") { model.addTest(.grokReply) }
        Button("Test: Claude Duet message") { model.addTest(.duetMessage) }
        Button("Test: Quack") { Quack.play() }
        Divider()
        switch model.chrome {
        case .granted: Text("Chrome tabs: connected")
        case .notRunning: Text("Chrome tabs: Chrome is closed")
        case .unknown: Text("Chrome tabs: waiting for permission")
        case .denied:
            Button("Chrome tabs: turn on in System Settings…") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
            }
        }
        if !model.ignoredSites.isEmpty {
            Menu("Ignored websites") {
                ForEach(model.ignoredSites, id: \.self) { site in
                    Button("Stop ignoring \(site)") { model.unignore(site: site) }
                }
            }
        }
        Divider()
        Button("Quit Mochi") { NSApplication.shared.terminate(nil) }
    }
}

/// The garden, anchored to the bottom. Drawn in one pass on purpose: an image view under
/// `clipShape` disappears from the live window once the opening animation settles.
private struct Meadow: View {
    var body: some View {
        Canvas { context, size in
            guard let meadow = Sprites.meadow else { return }
            context.clip(to: PixelRect(unit: 3, steps: [3, 1, 1]).path(in: CGRect(origin: .zero, size: size)))
            let width = CGFloat(meadow.width) * 3, height = CGFloat(meadow.height) * 3
            context.draw(
                Image(decorative: meadow, scale: 1).interpolation(.none),
                in: CGRect(x: ((size.width - width) / 6).rounded() * 3, y: size.height - height, width: width, height: height)
            )
        }
    }
}

/// Cream speech bubble with a pixel outline, a lilac lower edge and an optional tail toward Mochi.
struct BubbleBox: View {
    var highlighted = false
    var hasTail = false

    var body: some View {
        ZStack {
            PixelRect().fill(Sprites.ink.opacity(0.22)).offset(y: 4)
            PixelRect().fill(Sprites.ink)
            PixelRect().fill(highlighted ? Sprites.lilac : Sprites.lilacPale).padding(2)
            PixelRect().fill(highlighted ? .white : Sprites.cream).padding(2).padding(.bottom, 4)
        }
        .overlay(alignment: .leading) {
            if hasTail { Tail(fill: highlighted ? .white : Sprites.cream).offset(x: -8) }
        }
    }
}

private struct Tail: View {
    let fill: Color

    var body: some View {
        Canvas { context, _ in
            // Rows of a small left-pointing triangle: ink outline, then the bubble colour inside.
            for (row, inset) in [6, 4, 2, 0, 2, 4, 6].enumerated() {
                let y = CGFloat(row * 2), x = CGFloat(inset)
                context.fill(Path(CGRect(x: x, y: y, width: 10 - x, height: 2)), with: .color(Sprites.ink))
                if row > 0, row < 6 {
                    context.fill(Path(CGRect(x: x + 2, y: y, width: 10 - x, height: 2)), with: .color(fill))
                }
            }
        }
        .frame(width: 10, height: 14)
    }
}

private struct BubbleRow: View {
    let item: AttentionItem
    let hasTail: Bool
    @ObservedObject var model: MochiModel

    var body: some View {
        let hovering = model.hoveredItem == item.id

        Button {
            model.open(item)
        } label: {
            HStack(spacing: 9) {
                PixelImage(image: Sprites.flower(item.source, item.kind), scale: 2)

                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(Sprites.plum)
                        .lineLimit(1)
                    TimelineView(.periodic(from: .now, by: 20)) { timeline in
                        Text("\(item.detail) · \(ago(item.arrivedAt, now: timeline.date))")
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(Sprites.plumSoft)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 10)
            .padding(.trailing, 8)
            .padding(.bottom, 3)
            .frame(height: MochiModel.rowHeight)
            .background(BubbleBox(highlighted: hovering, hasTail: hasTail))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(y: hovering ? -2 : 0)
        .animation(.easeOut(duration: 0.12), value: hovering)
        .onHover { inside in
            if inside { model.hoveredItem = item.id } else if model.hoveredItem == item.id { model.hoveredItem = nil }
        }
        .accessibilityLabel("\(item.source.name): \(item.title), \(item.detail)")
        .contextMenu {
            Button("Snooze 10 minutes") { model.snooze(item, minutes: 10) }
            Button("Snooze 1 hour") { model.snooze(item, minutes: 60) }
            Divider()
            if let site = item.site { Button("Ignore \(site)") { model.ignore(site: site) } }
            Button("Dismiss") { model.dismiss(item) }
        }
    }

    private func ago(_ date: Date, now: Date) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        if minutes < 1 { return "just now" }
        if minutes < 60 { return "\(minutes) min ago" }
        return "\(minutes / 60) hr ago"
    }
}

private struct EmptyBubble: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("All clear!")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Sprites.plum)
            Text("Nothing needs you right now.")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sprites.plumSoft)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: MochiModel.rowHeight)
        .background(BubbleBox(hasTail: true))
    }
}
