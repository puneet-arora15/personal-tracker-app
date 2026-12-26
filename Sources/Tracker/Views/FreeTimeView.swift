import SwiftUI
import TrackerCore

/// Free time in the day's list: outlined instead of filled, so it doesn't look like something to do.
struct FreeRow: View {
    let slot: FreeSlot
    let isLast: Bool
    let tap: () -> Void

    var body: some View {
        Button(action: tap) {
            HStack(alignment: .top, spacing: 12) {
                Text(slot.start.display).font(.system(.caption2, design: .rounded, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(Theme.dim)
                    .frame(width: 54, alignment: .trailing).padding(.top, 14)
                VStack(spacing: 0) {
                    Circle().stroke(Theme.dim.opacity(0.5), lineWidth: 2).frame(width: 10, height: 10).padding(.top, 16)
                    if !isLast { Rectangle().fill(Theme.line).frame(width: 2).frame(maxHeight: .infinity) }
                }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Free time").font(.subheadline.weight(.semibold))
                        Text("\(slot.label) · \(slot.length)").font(.caption)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "plus").font(.footnote.weight(.bold))
                }
                .foregroundStyle(Theme.dim)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.dim.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                .contentShape(Rectangle())
                .padding(.bottom, 8)
            }
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Free time, \(slot.label)")
        .accessibilityHint("Plan something here")
    }
}

/// What could go into free time: a task that fits, or a block of the user's own. Leaving it free is fine too.
struct FreeTimeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let slot: FreeSlot
    @State private var editor: EditorTarget?
    @State private var saving = false
    @State private var error: String?

    /// Nil once it is over: then only a block can be added, to note what happened.
    private var left: FreeSlot? { slot.remaining(at: Date()) }

    private var tasks: [Todo] {
        guard let left else { return [] }
        return FreeTime.tasks(model.todos, sections: model.todoSections, blocks: model.plan(for: slot.date)?.blocks ?? [],
                              today: model.today, slot: left)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("\(slot.label) · \(slot.length)").font(.subheadline).foregroundStyle(Theme.dim)
                    if let error { Text(error).font(.subheadline).foregroundStyle(Theme.red) }
                    if let left, !tasks.isEmpty {
                        SectionLabel(text: "Tasks that fit")
                        ForEach(tasks.prefix(6)) { t in row(t, in: left) }
                    }
                    Button { editor = .new(date: slot.date, slot: left ?? slot) } label: { Label("Add a block", systemImage: "plus") }
                        .buttonStyle(SecondaryButtonStyle())
                    Button("Leave it free") { dismiss() }.buttonStyle(SecondaryButtonStyle())
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .disabled(saving)
            }
            .screenBackground()
            .navigationTitle("Free time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Close") { dismiss() } } }
            .sheet(item: $editor, onDismiss: { dismiss() }) { BlockEditorView(target: $0) }
        }
        .presentationBackground(Theme.bg)
    }

    private func row(_ t: Todo, in left: FreeSlot) -> some View {
        Button { plan(t, in: left) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                    Text("\(FreeTime.minutes(for: t, in: left) ?? 0) min from \(left.start.display)").font(.caption).foregroundStyle(Theme.dim)
                }
                Spacer()
                Image(systemName: "plus.circle.fill").foregroundStyle(Theme.accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
        .buttonStyle(PressableStyle())
        .accessibilityHint("Adds a block for this task")
    }

    private func plan(_ t: Todo, in left: FreeSlot) {
        guard !saving, let op = FreeTime.op(for: t, in: left) else { return }
        saving = true
        Task {
            let results = await model.apply([op])
            saving = false
            if let failed = results.first(where: { !$0.ok }) { error = failed.error ?? "Couldn't save" } else { dismiss() }
        }
    }
}
