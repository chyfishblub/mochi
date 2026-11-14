import SwiftUI

struct IslandView: View {
    @ObservedObject var model: MochiModel

    private let spring = Animation.spring(response: 0.45, dampingFraction: 0.72)

    var body: some View {
        let expanded = model.expanded
        let size = model.islandSize
        let shape = UnevenRoundedRectangle(
            cornerRadii: .init(
                topLeading: 0,
                bottomLeading: expanded ? 28 : 11,
                bottomTrailing: expanded ? 28 : 11,
                topTrailing: 0
            ),
            style: .continuous
        )

        ZStack(alignment: .top) {
            shape.fill(.black)
            if expanded {
                expandedContent
                    .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .top)))
            } else {
                collapsedContent
                    .transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .animation(spring, value: expanded)
        .animation(spring, value: model.visibleItems.count)
        .animation(spring, value: model.metrics)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: Collapsed: a tiny peek

    private var collapsedContent: some View {
        let m = model.metrics
        let count = model.visibleItems.count
        let duck = min(m.menuBarHeight - 2, 30)

        return HStack(spacing: 0) {
            ZStack {
                if count > 0 {
                    Text("\(count)")
                        .font(Doodle.font(12, bold: true))
                        .foregroundStyle(Doodle.ink)
                        .frame(width: 22, height: 22)
                        .background(WobblyBlob(seed: count).fill(Doodle.cream))
                        .transition(.scale)
                }
            }
            .frame(width: MochiModel.wing)

            Color.clear.frame(width: m.hasNotch ? m.notchWidth : 6)

            PeekDuck(size: duck, restless: model.restless)
                .offset(y: (m.menuBarHeight - duck) / 2 + duck * 0.2)
                .frame(width: MochiModel.wing)
                .contextMenu { duckMenu }
        }
        .frame(height: m.menuBarHeight)
    }

    // MARK: Expanded: Mochi and its bubbles

    private var expandedContent: some View {
        let m = model.metrics
        let items = model.visibleItems
        let shown = Array(items.prefix(MochiModel.maxRows))

        return VStack(spacing: 0) {
            HStack {
                Text("Mochi says…")
                Spacer()
                Text(items.isEmpty ? "all clear" : "\(items.count) waiting")
            }
            .font(Doodle.font(12))
            .foregroundStyle(Doodle.cream.opacity(0.8))
            .padding(.horizontal, 18)
            .frame(height: m.menuBarHeight)

            HStack(alignment: .bottom, spacing: 8) {
                DuckView(size: MochiModel.duckSize, excited: model.nagging)
                    .contextMenu { duckMenu }

                VStack(spacing: MochiModel.rowSpacing) {
                    if items.isEmpty {
                        EmptyBubble()
                    } else {
                        ForEach(shown) { item in
                            BubbleRow(item: item, model: model)
                                .transition(.scale(scale: 0.6, anchor: .leading).combined(with: .opacity))
                        }
                        if items.count > shown.count {
                            Text("+ \(items.count - shown.count) more waiting")
                                .font(Doodle.font(11.5))
                                .foregroundStyle(Doodle.cream.opacity(0.75))
                                .frame(height: 14)
                        }
                    }
                }
            }
            .padding(.top, 8)
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
    }

    @ViewBuilder
    private var duckMenu: some View {
        Button("Test: Claude needs an answer") { model.addTest(.claudeWaiting) }
        Button("Test: Claude finished") { model.addTest(.claudeFinished) }
        Button("Test: Claude hit a problem") { model.addTest(.claudeError) }
        Button("Test: Chrome tab") { model.addTest(.chromeTab) }
        Button("Test: Grok replied") { model.addTest(.grokReply) }
        Divider()
        Button("Quit Mochi") { NSApplication.shared.terminate(nil) }
    }
}

private struct BubbleRow: View {
    let item: AttentionItem
    @ObservedObject var model: MochiModel

    var body: some View {
        let seed = item.id.hashValue & 0xFFFF
        let hovering = model.hoveredItem == item.id

        Button {
            model.open(item)
        } label: {
            HStack(spacing: 10) {
                Text(item.source.letter)
                    .font(Doodle.font(12, bold: true))
                    .foregroundStyle(Doodle.ink)
                    .frame(width: 30, height: 30)
                    .background(WobblyBlob(seed: seed &+ 3).fill(item.source.color))
                    .overlay(WobblyBlob(seed: seed &+ 3).stroke(Doodle.ink, lineWidth: 1.6))

                VStack(alignment: .leading, spacing: 0) {
                    Text(item.title)
                        .font(Doodle.font(14, bold: true))
                        .foregroundStyle(Doodle.ink)
                        .lineLimit(1)
                    TimelineView(.periodic(from: .now, by: 20)) { timeline in
                        Text("\(item.detail) · \(ago(item.arrivedAt, now: timeline.date))")
                            .font(Doodle.font(11.5))
                            .foregroundStyle(Doodle.ink.opacity(0.65))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(height: MochiModel.rowHeight)
            .background(WobblyRect(seed: seed).fill(hovering ? Color.white : Doodle.cream))
            .overlay(WobblyRect(seed: seed).stroke(Doodle.ink, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .scaleEffect(hovering ? 1.02 : 1)
        .animation(.spring(response: 0.25, dampingFraction: 0.6), value: hovering)
        .onHover { inside in
            if inside { model.hoveredItem = item.id } else if model.hoveredItem == item.id { model.hoveredItem = nil }
        }
        .contextMenu {
            Button("Snooze 10 minutes") { model.snooze(item, minutes: 10) }
            Button("Snooze 1 hour") { model.snooze(item, minutes: 60) }
            Divider()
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
        HStack {
            Text("All clear! Nothing needs you.")
                .font(Doodle.font(14, bold: true))
                .foregroundStyle(Doodle.ink)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(height: MochiModel.rowHeight)
        .background(WobblyRect(seed: 7).fill(Doodle.cream))
        .overlay(WobblyRect(seed: 7).stroke(Doodle.ink, lineWidth: 2))
    }
}
