import AppKit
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
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipShape(shape)
        .animation(spring, value: expanded)
        .animation(spring, value: model.visibleItems.count)
        .animation(spring, value: model.tasks)
        .animation(spring, value: model.showsNotepad)
        .animation(spring, value: model.showAllAlerts)
        .animation(spring, value: model.showDone)
        .animation(spring, value: model.showAllEvents)
        .animation(spring, value: model.agenda)
        .animation(spring, value: model.metrics)
        .animation(spring, value: model.setup)
        .animation(spring, value: model.focus?.taskID)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: Closed: Mochi peeks out beside the notch

    private var collapsedContent: some View {
        let m = model.metrics
        let count = model.visibleItems.count
        // Whole or half points keep the pixels crisp.
        let scale: CGFloat = m.menuBarHeight >= 32 ? 1.5 : 1

        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ZStack {
                    if let focus = model.focus {
                        HStack(spacing: 4) {
                            Text(model.focusPrompt == .finished ? "Done" : FocusText.clock(focus.length - model.shownElapsed))
                                .font(.system(size: 12.5, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(focus.isRunning ? Sprites.cream : Sprites.lilac.opacity(0.7))
                            if count > 0 {
                                Rectangle().fill(Sprites.lilac).frame(width: 6, height: 6)
                            }
                        }
                    } else if count > 0 {
                        Text("\(count)")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(Sprites.plum)
                            .frame(width: 22, height: 18)
                            .background(PixelRect(unit: 2, steps: [2, 1]).fill(Sprites.lilac))
                            .transition(.scale)
                    }
                }
                .frame(width: model.wingWidth)

                Color.clear.frame(width: m.hasNotch ? m.notchWidth : 6)

                PixelImage(image: Sprites.face(model.face), scale: scale)
                    .frame(width: model.wingWidth, height: m.menuBarHeight, alignment: .bottom)
                    .contentShape(Rectangle())
                    .contextMenu { mochiMenu }
            }
            .frame(height: m.menuBarHeight)

            if model.focus != nil {
                GrowBar(fraction: model.focusFraction, marks: model.focusMarks)
                    .padding(.horizontal, 10)
                    .frame(height: MochiModel.growBarHeight)
            }
        }
    }

    // MARK: Open: a little meadow with one bubble, and the notepad when the user looks

    private var expandedContent: some View {
        VStack(spacing: 0) {
            HStack {
                Text(heading)
                    .lineLimit(1)
                Spacer()
                Text(status)
                    .foregroundStyle(Sprites.lilac)
            }
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundStyle(Sprites.cream)
            .padding(.horizontal, 18)
            .frame(height: model.metrics.menuBarHeight)

            Meadow()
                .overlay(alignment: .bottom) {
                    if model.focus != nil, model.setup == nil {
                        GrowBar(fraction: model.focusFraction, marks: model.focusMarks)
                            .frame(height: 9)
                            .padding(.horizontal, 9)
                            .padding(.bottom, 3)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    MochiSprite(pose: model.pose)
                        .padding(.leading, 2)
                        .padding(.bottom, 5)
                        .contextMenu { mochiMenu }
                }
                .overlay(alignment: .topLeading) {
                    HeadlineBubble(model: model)
                        .padding(.top, 12)
                        .padding(.leading, 126)
                        .padding(.trailing, 14)
                }
                .frame(height: MochiModel.gardenHeight)
                .padding(.horizontal, MochiModel.frame)
                .padding(.bottom, MochiModel.frame)

            if model.showsNotepad {
                Group {
                    if let setup = model.setup {
                        SetupCard(model: model, setup: setup)
                            .frame(height: max(SetupCard.height(custom: setup.custom), model.setupFloor))
                    } else {
                        Notepad(model: model)
                    }
                }
                .padding(.horizontal, MochiModel.frame)
                .padding(.bottom, MochiModel.frame)
                .transition(.opacity)
            }
        }
    }

    private var heading: String {
        if model.setup != nil { return "New focus" }
        return model.focusTask?.title ?? "Mochi says…"
    }

    private var status: String {
        if model.focus != nil, model.setup == nil { return model.focusStatus }
        var parts: [String] = []
        let waiting = model.visibleItems.count
        if waiting > 0 { parts.append("\(waiting) waiting") }
        if model.openTasks > 0 { parts.append("\(model.openTasks) to do") }
        return parts.isEmpty ? "All clear" : parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var mochiMenu: some View {
        Menu("Test") {
            Button("Claude needs an answer") { model.addTest(.claudeWaiting) }
            Button("Claude finished") { model.addTest(.claudeFinished) }
            Button("Claude hit a problem") { model.addTest(.claudeError) }
            Button("Chrome tab") { model.addTest(.chromeTab) }
            Button("Grok replied") { model.addTest(.grokReply) }
            Button("Claude Duet message") { model.addTest(.duetMessage) }
            Button("Event in 8 minutes") { model.addTest(.event) }
            Button("Quack") { Quack.play() }
            if model.focus?.isRunning == true {
                Button("Focus: skip to the next check-in") { model.skipToNextCheckIn() }
            }
        }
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
        switch model.calendarAccess {
        case .granted:
            Menu("Calendars") {
                ForEach(model.calendars) { choice in
                    Toggle("\(choice.name) (\(choice.account))", isOn: Binding(
                        get: { !model.hiddenCalendars.contains(choice.id) },
                        set: { model.setCalendar(choice.id, shown: $0) }
                    ))
                }
            }
        case .denied:
            Button("Calendar: turn on in System Settings…") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
            }
        default: Text("Calendar: waiting for permission")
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

/// The single most important thing right now, with at most three buttons.
private struct HeadlineBubble: View {
    @ObservedObject var model: MochiModel

    struct Choice {
        let title: String
        let action: () -> Void
    }

    var body: some View {
        if model.setup != nil {
            bubble("Let's focus!", model.setupClash().map { "Heads up: \($0.title) at \($0.start.clockTime)" } ?? "I'll keep the rest quiet.")
        } else {
            switch model.headline {
            case .ask: question
            case .focus: session
            case .alert: alert
            case .allClear: bubble("All clear!", model.nextUp ?? "Nothing needs you right now.")
            }
        }
    }

    @ViewBuilder
    private var alert: some View {
        if let item = model.headlineItem, let event = model.event(for: item) {
            bubble(item.title, item.detail, flower: Sprites.flower(item.source, item.kind), choices: choices(item, event))
                .onTapGesture { model.open(item) }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Calendar: \(item.title), \(item.detail)")
        } else if let item = model.headlineItem {
            TimelineView(.periodic(from: .now, by: 20)) { timeline in
                bubble(item.title, "\(item.detail) · \(ago(item.arrivedAt, now: timeline.date))",
                       flower: Sprites.flower(item.source, item.kind),
                       choices: [
                           Choice(title: "Open") { model.open(item) },
                           Choice(title: "Snooze 10 min") { model.snooze(item, minutes: 10) },
                           Choice(title: "Dismiss") { model.dismiss(item) },
                       ])
            }
            .onTapGesture { model.open(item) }
            .alertMenu(item, model)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(item.source.name): \(item.title), \(item.detail)")
        }
    }

    private func choices(_ item: AttentionItem, _ event: DayEvent) -> [Choice] {
        let gotIt = Choice(title: "Got it") { model.dismiss(item) }
        if event.link != nil { return [Choice(title: "Join") { model.open(item) }, gotIt] }
        if event.isMeeting { return [gotIt, Choice(title: "Open Calendar") { model.open(item) }] }
        if model.focus != nil { return [gotIt, Choice(title: "Switch to it") { model.openSetup(for: event) }] }
        return [Choice(title: "Focus on it") { model.openSetup(for: event) }, gotIt]
    }

    @ViewBuilder
    private var question: some View {
        let task = model.focusTask?.title ?? "your task"
        switch model.focusPrompt {
        case .checkIn(let point):
            bubble("\(FocusText.milestone(point)) in!", "Still on \(task)?", choices: [
                Choice(title: "Still on it") { model.stillOnIt() },
                Choice(title: "I drifted") { model.drifted() },
            ])
        case .drifted:
            bubble("No worries.", "Back to \(task)?", choices: [
                Choice(title: "Back to it") { model.backToIt() },
                Choice(title: "Take a break") { model.takeBreak() },
            ])
        case .finished:
            bubble("\(FocusText.milestone(model.shownElapsed)) done!", "How did \(task) go?", choices: [
                Choice(title: "Tick it off") { model.tickOffFocus() },
                Choice(title: "+30 min") { model.addHalfHour() },
                Choice(title: "Not finished") { model.endFocus() },
            ])
        case .wake:
            bubble("Welcome back!", "Carry on with \(task)?", choices: [
                Choice(title: "Carry on") { model.carryOn() },
                Choice(title: "Stop") { model.endFocus() },
            ])
        case nil:
            EmptyView()
        }
    }

    @ViewBuilder
    private var session: some View {
        if let focus = model.focus {
            let done = model.shownElapsed
            if focus.isRunning {
                let next = focus.checkPoints.first { $0 > done }
                bubble(done < 60 ? "Off we go!" : "\(FocusText.span(done)) in. Going well!",
                       next.map { "Next check-in in \(FocusText.span($0 - done, roundingUp: true))" }
                           ?? "\(FocusText.span(focus.length - done, roundingUp: true)) to go",
                       choices: [
                           Choice(title: "Pause") { model.pauseOrResume() },
                           Choice(title: "+15 min") { model.extendFocus(minutes: 15) },
                           Choice(title: "Finish") { model.finishEarly() },
                       ])
            } else {
                bubble("Paused at \(FocusText.span(done))", "\(model.focusTask?.title ?? "Your task") can wait a moment.", choices: [
                    Choice(title: "Resume") { model.pauseOrResume() },
                    Choice(title: "Finish") { model.finishEarly() },
                    Choice(title: "Stop") { model.endFocus() },
                ])
            }
        }
    }

    private func bubble(_ title: String, _ detail: String, flower: CGImage? = nil, choices: [Choice] = []) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let flower { PixelImage(image: flower, scale: 2) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(Sprites.plum)
                        .lineLimit(1)
                    Text(detail)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Sprites.plumSoft)
                        .lineLimit(1)
                }
            }
            .frame(height: choices.isEmpty ? nil : 34)
            if !choices.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(choices.enumerated()), id: \.offset) { index, choice in
                        PixelButton(title: choice.title, primary: index == 0, action: choice.action)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: choices.isEmpty ? 58 : 92)
        .background(BubbleBox(hasTail: true))
        .contentShape(Rectangle())
    }

    private func ago(_ date: Date, now: Date) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        if minutes < 1 { return "just now" }
        if minutes < 60 { return "\(minutes) min ago" }
        return "\(minutes / 60) hr ago"
    }
}

/// A chunky pixel button.
struct PixelButton: View {
    let title: String
    var primary = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Sprites.plum)
                .fixedSize()
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background {
                    ZStack {
                        PixelRect(unit: 2, steps: [1]).fill(Sprites.ink)
                        PixelRect(unit: 2, steps: [1]).fill(primary ? Sprites.lilac : .white).padding(2)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

extension View {
    /// The right-click choices every alert offers.
    @MainActor
    func alertMenu(_ item: AttentionItem, _ model: MochiModel) -> some View {
        contextMenu {
            Button("Snooze 10 minutes") { model.snooze(item, minutes: 10) }
            Button("Snooze 1 hour") { model.snooze(item, minutes: 60) }
            Divider()
            if let site = item.site { Button("Ignore \(site)") { model.ignore(site: site) } }
            Button("Dismiss") { model.dismiss(item) }
        }
    }
}

/// Cream speech bubble with a pixel outline, a lilac lower edge and an optional tail toward Mochi.
struct BubbleBox: View {
    var hasTail = false

    var body: some View {
        ZStack {
            PixelRect().fill(Sprites.ink.opacity(0.22)).offset(y: 4)
            PixelRect().fill(Sprites.ink)
            PixelRect().fill(Sprites.lilacPale).padding(2)
            PixelRect().fill(Sprites.cream).padding(2).padding(.bottom, 4)
        }
        .overlay(alignment: .leading) {
            if hasTail { Tail(fill: Sprites.cream).offset(x: -8) }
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
