import AppKit
import SwiftUI

/// The notepad under the garden, shown while the mouse is on Mochi: what needs the user, then today.
struct Notepad: View {
    @ObservedObject var model: MochiModel

    static let rowHeight: CGFloat = 27
    static let topPad: CGFloat = 4
    static let headingHeight: CGFloat = 28
    static let moreHeight: CGFloat = 22
    static let dividerHeight: CGFloat = 11
    static let addHeight: CGFloat = 30
    static let bottomPad: CGFloat = 8
    /// Longer lists scroll, so the notepad always fits inside the window.
    static let maxRows = 6
    /// Events and tasks share one list.
    static let maxToday = 8

    /// Worked out rather than measured, because the island's size decides where clicks land.
    static func height(alerts: Int, hidden: Int, today: Int) -> CGFloat {
        var height = topPad + headingHeight + CGFloat(min(today, maxToday)) * rowHeight + addHeight + bottomPad
        if alerts > 0 {
            height += headingHeight + CGFloat(min(alerts, maxRows)) * rowHeight + (hidden > 0 ? moreHeight : 0) + dividerHeight
        }
        return height
    }

    var body: some View {
        let alerts = model.alertRows
        let tasks = model.shownTasks
        let today = model.todayRows

        VStack(spacing: 0) {
            if !alerts.isEmpty {
                heading("Needs you") { note("\(model.visibleItems.count)") }
                list(alerts.count, max: Self.maxRows) { ForEach(alerts) { AlertRow(item: $0, model: model) } }
                if model.hiddenAlerts > 0 {
                    Button { model.showAllAlerts = true } label: {
                        note("+\(model.hiddenAlerts) more")
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                            .padding(.leading, 39)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(height: Self.moreHeight)
                }
                Rectangle()
                    .fill(Sprites.lilacPale)
                    .frame(height: 2)
                    .padding(.horizontal, 14)
                    .frame(height: Self.dividerHeight)
            }

            heading("Today") { doneCount }
            list(today, max: Self.maxToday) {
                if !model.agenda.allDay.isEmpty { AllDayRow(titles: model.agenda.allDay) }
                ForEach(model.eventLines) { EventRow(event: $0.event, running: $0.running, model: model) }
                if model.hiddenEvents > 0 {
                    Button { model.showAllEvents = true } label: {
                        note("+\(model.hiddenEvents) later")
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                            .padding(.leading, 39)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(height: Self.rowHeight)
                }
                ForEach(tasks) { TaskRow(task: $0, model: model) }
            }
            addRow
        }
        .padding(.top, Self.topPad)
        .padding(.bottom, Self.bottomPad)
        .frame(height: Self.height(alerts: alerts.count, hidden: model.hiddenAlerts, today: today), alignment: .top)
        .background(BubbleBox())
    }

    /// "1 of 4 done". Clicking it shows the finished ones.
    @ViewBuilder
    private var doneCount: some View {
        let done = model.tasks.count - model.openTasks
        if done > 0 {
            Button { model.showDone.toggle() } label: {
                note("\(done) of \(model.tasks.count) done \(model.showDone ? "▾" : "▸")")
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(model.showDone ? "Hides finished tasks" : "Shows finished tasks")
        } else if !model.tasks.isEmpty {
            note("0 of \(model.tasks.count) done")
        }
    }

    private var addRow: some View {
        HStack(spacing: 9) {
            Text("+")
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .frame(width: 16)
            if model.typing {
                TaskField(model: model).frame(height: 20)
            } else {
                Text(model.draft.isEmpty ? (model.tasks.isEmpty ? "What's the plan for today?" : "Add a task") : model.draft)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Sprites.plumSoft)
        .padding(.horizontal, 12)
        .frame(height: Self.addHeight)
        .contentShape(Rectangle())
        .onTapGesture { if !model.typing { model.typing = true } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func heading(_ title: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Sprites.plum)
            Spacer()
            trailing()
        }
        .padding(.horizontal, 14)
        .frame(height: Self.headingHeight)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .medium, design: .rounded))
            .foregroundStyle(Sprites.plumSoft)
    }

    @ViewBuilder
    private func list(_ count: Int, max: Int, @ViewBuilder rows: () -> some View) -> some View {
        if count > max {
            ScrollView { VStack(spacing: 0) { rows() } }.frame(height: CGFloat(max) * Self.rowHeight)
        } else {
            VStack(spacing: 0) { rows() }
        }
    }
}

/// One alert that is not in the bubble. A click takes the user there.
private struct AlertRow: View {
    let item: AttentionItem
    @ObservedObject var model: MochiModel

    var body: some View {
        let hovering = model.hoveredItem == item.id

        Button { model.open(item) } label: {
            HStack(spacing: 9) {
                PixelImage(image: Sprites.flower(item.source, item.kind), scale: 1)
                    .frame(width: 16)
                Text(item.title)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Sprites.plum)
                    .lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: 8)
                Text(item.detail)
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sprites.plumSoft)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .frame(height: Notepad.rowHeight)
            .background(hovering ? Sprites.lilacPale.opacity(0.6) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 2)
        .onHover { inside in
            if inside { model.hoveredItem = item.id } else if model.hoveredItem == item.id { model.hoveredItem = nil }
        }
        .accessibilityLabel("\(item.source.name): \(item.title), \(item.detail)")
        .alertMenu(item, model)
    }
}

/// All-day events, on one quiet line.
private struct AllDayRow: View {
    let titles: [String]

    var body: some View {
        HStack(spacing: 9) {
            PixelImage(image: Sprites.flower(.calendar, .event), scale: 1).frame(width: 16)
            Text(titles.joined(separator: " · ")).lineLimit(1)
            Spacer(minLength: 8)
            Text("all day").fixedSize()
        }
        .font(.system(size: 11.5, weight: .medium, design: .rounded))
        .foregroundStyle(Sprites.plumSoft)
        .padding(.horizontal, 14)
        .frame(height: Notepad.rowHeight)
        .accessibilityElement(children: .combine)
    }
}

/// One event. A click joins the call, or opens Calendar when there is none.
private struct EventRow: View {
    let event: DayEvent
    let running: Bool
    @ObservedObject var model: MochiModel

    var body: some View {
        let hovering = model.hoveredEvent == event.id

        HStack(spacing: 6) {
            Button { model.show(event) } label: {
                HStack(spacing: 9) {
                    PixelImage(image: Sprites.flower(.calendar, .event), scale: 1).frame(width: 16)
                    Text(event.title)
                        .font(.system(size: 13, weight: running ? .bold : .medium, design: .rounded))
                        .foregroundStyle(Sprites.plum)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(running ? "until \(event.end.clockTime)" : event.start.clockTime)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Sprites.plumSoft)
                        .fixedSize()
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(event.title), \(event.hours)")
            .accessibilityHint(event.link == nil ? "Opens Calendar" : "Joins the call")

            // Only time the user blocked for themself can become a focus session.
            if hovering, !event.isMeeting {
                Button { model.openSetup(for: event) } label: {
                    PlayIcon()
                        .frame(width: 18, height: Notepad.rowHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Focus on \(event.title)")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 12)
        .frame(height: Notepad.rowHeight)
        .background(hovering ? Sprites.lilacPale.opacity(0.6) : .clear)
        .padding(.horizontal, 2)
        .onHover { inside in
            if inside { model.hoveredEvent = event.id } else if model.hoveredEvent == event.id { model.hoveredEvent = nil }
        }
        .contextMenu {
            if !event.isMeeting { Button("Focus on this…") { model.openSetup(for: event) } }
            Button(event.link == nil ? "Open Calendar" : "Join the call") { model.show(event) }
        }
    }
}

private struct TaskRow: View {
    let task: DayTask
    @ObservedObject var model: MochiModel

    var body: some View {
        let done = task.doneAt != nil
        let hovering = model.hoveredTask == task.id
        let days = task.daysWaiting()
        let focused = model.focus?.taskID == task.id
        let running = focused && model.focus?.isRunning == true

        HStack(spacing: 6) {
            Button { model.toggle(task) } label: {
                HStack(spacing: 9) {
                    CheckBox(done: done)
                    Text(task.title)
                        .font(.system(size: 13, weight: focused ? .bold : .medium, design: .rounded))
                        .strikethrough(done)
                        .foregroundStyle(done ? Sprites.plumSoft.opacity(0.75) : Sprites.plum)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    if focused {
                        Text(running ? "focusing now" : "paused")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Sprites.plumSoft)
                    } else if days > 0, !done {
                        Text(days == 1 ? "since yesterday" : "\(days) days")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Sprites.plumSoft)
                    }
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.title)
            .accessibilityValue(done ? "done" : "not done")

            Button {
                if focused { model.pauseOrResume() } else { model.openSetup(for: task) }
            } label: {
                PlayIcon(paused: running)
                    .frame(width: 18, height: Notepad.rowHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(!done && (hovering || focused) ? 1 : 0)
            .disabled(done)
            .accessibilityLabel(running ? "Pause" : "Focus on \(task.title)")

            Button { model.remove(task) } label: {
                Text("×")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Sprites.plumSoft)
                    .frame(width: 18, height: Notepad.rowHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(hovering ? 1 : 0)
            .accessibilityLabel("Delete \(task.title)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .frame(height: Notepad.rowHeight)
        .background(focused ? Sprites.lilacPale : hovering ? Sprites.lilacPale.opacity(0.6) : .clear)
        .padding(.horizontal, 2)
        .onHover { inside in
            if inside { model.hoveredTask = task.id } else if model.hoveredTask == task.id { model.hoveredTask = nil }
        }
        .contextMenu {
            if !done, !focused { Button("Focus on this…") { model.openSetup(for: task) } }
            Button("Edit") { model.edit(task) }
            if !done { Button("Move to top") { model.moveToTop(task) } }
            Divider()
            Button("Delete") { model.remove(task) }
        }
    }
}

/// A pixel tick box, two points per pixel.
private struct CheckBox: View {
    let done: Bool

    var body: some View {
        ZStack {
            PixelRect(unit: 2, steps: [1]).fill(Sprites.ink)
            PixelRect(unit: 2, steps: [1]).fill(done ? Sprites.lilac : .white).padding(2)
            if done {
                Canvas { context, _ in
                    for (x, y) in [(2, 4), (3, 5), (4, 4), (5, 3)] {
                        context.fill(Path(CGRect(x: x * 2, y: y * 2 - 2, width: 2, height: 4)), with: .color(Sprites.ink))
                    }
                }
            }
        }
        .frame(width: 16, height: 16)
    }
}

/// A plain AppKit text field. Return adds the task and stays ready for the next one; Escape stops.
private struct TaskField: NSViewRepresentable {
    let model: MochiModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> NSTextField {
        let field = FocusedField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.textColor = NSColor(Sprites.plum)
        field.placeholderAttributedString = NSAttributedString(
            string: "Type a task, then press Return",
            attributes: [.foregroundColor: NSColor(Sprites.plumSoft), .font: Self.font]
        )
        field.font = Self.font
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.stringValue = model.draft
        field.delegate = context.coordinator
        field.setAccessibilityLabel("New task")
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        if field.stringValue != model.draft { field.stringValue = model.draft }
    }

    private static var font: NSFont {
        let base = NSFont.systemFont(ofSize: 13, weight: .medium)
        return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 13) } ?? base
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        let model: MochiModel
        init(model: MochiModel) { self.model = model }

        func controlTextDidChange(_ note: Notification) {
            if let field = note.object as? NSTextField { model.draft = field.stringValue }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)):
                model.submitDraft()
                // Clear at once: waiting for the next redraw would glue fast typing onto the old text.
                textView.string = model.draft
            case #selector(NSResponder.cancelOperation(_:)): model.cancelDraft()
            default: return false
            }
            return true
        }
    }

    private final class FocusedField: NSTextField {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.window?.makeFirstResponder(self)
                self.currentEditor()?.selectedRange = NSRange(location: self.stringValue.utf16.count, length: 0)
            }
        }

        /// Mochi has no Edit menu, so the usual shortcuts are passed on by hand.
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
            guard currentEditor() != nil, flags == .command || flags == [.command, .shift] else { return super.performKeyEquivalent(with: event) }
            let action: Selector
            switch (event.charactersIgnoringModifiers?.lowercased(), flags == .command) {
            case ("x", true): action = #selector(NSText.cut(_:))
            case ("c", true): action = #selector(NSText.copy(_:))
            case ("v", true): action = #selector(NSText.paste(_:))
            case ("a", true): action = #selector(NSText.selectAll(_:))
            case ("z", true): action = Selector(("undo:"))
            case ("z", false): action = Selector(("redo:"))
            default: return super.performKeyEquivalent(with: event)
            }
            return NSApp.sendAction(action, to: nil, from: self) || (currentEditor()?.tryToPerform(action, with: self) ?? false)
        }
    }
}
