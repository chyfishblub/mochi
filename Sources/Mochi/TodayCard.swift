import AppKit
import SwiftUI

/// Today's list: a notepad under the garden, shown while the mouse is on Mochi.
struct TodayCard: View {
    @ObservedObject var model: MochiModel

    static let rowHeight: CGFloat = 27
    static let maxRows = 6

    static func height(tasks: Int) -> CGFloat {
        34 + CGFloat(min(tasks, maxRows)) * rowHeight + 38
    }

    var body: some View {
        let tasks = model.orderedTasks
        VStack(spacing: 0) {
            HStack {
                Text("Today")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Sprites.plum)
                Spacer()
                if !tasks.isEmpty {
                    Text("\(tasks.count - model.openTasks) of \(tasks.count) done")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Sprites.plumSoft)
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 34)

            if tasks.count > Self.maxRows {
                ScrollView { rows(tasks) }.frame(height: CGFloat(Self.maxRows) * Self.rowHeight)
            } else {
                rows(tasks)
            }

            HStack(spacing: 9) {
                Text("+")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .frame(width: 16)
                if model.typing {
                    TaskField(model: model).frame(height: 20)
                } else {
                    Text(model.draft.isEmpty ? (tasks.isEmpty ? "What's the plan for today?" : "Add a task") : model.draft)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Sprites.plumSoft)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .contentShape(Rectangle())
            .onTapGesture { if !model.typing { model.typing = true } }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            Spacer(minLength: 0)
        }
        .frame(height: Self.height(tasks: tasks.count))
        .background(BubbleBox())
    }

    private func rows(_ tasks: [DayTask]) -> some View {
        VStack(spacing: 0) {
            ForEach(tasks) { TaskRow(task: $0, model: model) }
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

        HStack(spacing: 6) {
            Button { model.toggle(task) } label: {
                HStack(spacing: 9) {
                    CheckBox(done: done)
                    Text(task.title)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .strikethrough(done)
                        .foregroundStyle(done ? Sprites.plumSoft.opacity(0.75) : Sprites.plum)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    if days > 0, !done {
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

            Button { model.remove(task) } label: {
                Text("×")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Sprites.plumSoft)
                    .frame(width: 18, height: TodayCard.rowHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(hovering ? 1 : 0)
            .accessibilityLabel("Delete \(task.title)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .frame(height: TodayCard.rowHeight)
        .background(hovering ? Sprites.lilacPale.opacity(0.6) : .clear)
        .padding(.horizontal, 2)
        .onHover { inside in
            if inside { model.hoveredTask = task.id } else if model.hoveredTask == task.id { model.hoveredTask = nil }
        }
        .contextMenu {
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
