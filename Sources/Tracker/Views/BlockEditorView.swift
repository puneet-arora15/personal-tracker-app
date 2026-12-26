import SwiftUI
import TrackerCore

/// A checklist row being edited; its own id keeps new (id-less) items distinct in the list.
struct EditableItem: Identifiable { var id = UUID(); var item: Item }

enum EditorTarget: Identifiable {
    /// [slot] is the free time to fill, when the user tapped one
    case new(date: String, slot: FreeSlot? = nil)
    case edit(date: String, block: Block)

    var id: String {
        switch self {
        case .new(let d, _): return "new-\(d)"
        case .edit(let d, let b): return "edit-\(d)-\(b.id)"
        }
    }
}

/// Add or change a block. Saving builds the same `PlanOp`s the chat proposes, so manual edits and chat edits share one code path.
struct BlockEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let target: EditorTarget

    @State private var title = ""
    @State private var emoji = ""
    @State private var note = ""
    @State private var start = Date()
    @State private var hasEnd = false
    @State private var end = Date()
    @State private var resume = true
    @State private var items: [EditableItem] = []
    @State private var saving = false
    @State private var error: String?
    @State private var confirmDelete = false

    private var date: String { switch target { case .new(let d, _): return d; case .edit(let d, _): return d } }
    private var original: Block? { if case .edit(_, let b) = target { return b } else { return nil } }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField("Title", text: $title).font(.headline)
                        TextField("Emoji", text: $emoji).onChange(of: emoji) { _, v in if v.count > 2 { emoji = String(v.prefix(2)) } }
                    }
                    Section("Time") {
                        DatePicker("Starts", selection: $start, displayedComponents: .hourAndMinute)
                        Toggle("Set an end time", isOn: $hasEnd.animation())
                        if hasEnd { DatePicker("Ends", selection: $end, displayedComponents: .hourAndMinute) }
                        if original == nil && hasEnd {
                            Toggle("Resume the block it interrupts", isOn: $resume)
                        }
                    }
                    Section("Note") { TextField("Optional", text: $note, axis: .vertical).lineLimit(1...4) }
                    Section("Checklist") {
                        ForEach($items) { $row in TextField("Item", text: $row.item.label) }
                            .onDelete { items.remove(atOffsets: $0) }
                        ActionRow(title: "Add item", icon: "plus") { items.append(EditableItem(item: Item(id: "", label: ""))); return nil }
                    }
                    if let error { Section { Text(error).foregroundStyle(Theme.red) } }
                    if let b = original, !b.isBookend && !b.isMidnightClose {
                        Section { ActionRow(title: "Delete block", icon: "trash", role: .destructive) { confirmDelete = true; return nil } }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle(original == nil ? "New block" : "Edit block")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { Task { await save() } }.fontWeight(.semibold).disabled(saving || title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("Delete this block?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { Task { await delete() } }
            }
            .onAppear(perform: load)
        }
        .presentationBackground(Theme.bg)
    }

    private func load() {
        if let b = original {
            title = b.title; emoji = b.emoji; note = b.note; items = b.items.map { EditableItem(item: $0) }
            start = b.start.asDate(on: date)
            if let e = ScheduleMath.endMinutes([b]).first, b.explicitEnd != nil || TimeOfDay.parseLabel(b.label) != nil {
                end = TimeOfDay(minutes: e).asDate(on: date)
            }
            hasEnd = false
        } else if case .new(_, let slot?) = target {
            start = slot.start.asDate(on: date)
            end = TimeOfDay(minutes: min(slot.end.minutes, 24 * 60 - 1)).asDate(on: date)   // the picker has no 24:00
            hasEnd = true
        } else {
            let now = Date()
            let base = date == model.today ? now.addingTimeInterval(15 * 60) : TimeOfDay(minutes: 9 * 60).asDate(on: date)
            let mins = TimeOfDay(date: base).minutes
            start = TimeOfDay(minutes: (mins / 15) * 15).asDate(on: date)
            end = start.addingTimeInterval(30 * 60)
        }
    }

    private func save() async {
        saving = true; defer { saving = false }
        let cleanItems = items.map(\.item).filter { !$0.label.trimmingCharacters(in: .whitespaces).isEmpty }
        let startTime = TimeOfDay(date: start)
        var op: PlanOp
        if let b = original {
            op = PlanOp(.updateBlock, date: date, blockId: b.serverID)
            if startTime != b.start { op.time = startTime.hhmm }
            if hasEnd { op.endTime = TimeOfDay(date: end).hhmm }
            if title != b.title { op.title = title }
            if emoji != b.emoji { op.emoji = emoji }
            if note != b.note { op.note = note }
            if cleanItems != b.items { op.items = cleanItems }
        } else {
            op = PlanOp(.addBlock, date: date, time: startTime.hhmm, endTime: hasEnd ? TimeOfDay(date: end).hhmm : nil,
                        title: title, emoji: emoji, note: note, items: cleanItems, resume: resume)
        }
        let results = await model.apply([op])
        if let f = results.first(where: { !$0.ok }) { error = f.error ?? "Couldn't save"; return }
        dismiss()
    }

    private func delete() async {
        guard let b = original else { return }
        let results = await model.apply([PlanOp(.deleteBlock, date: date, blockId: b.serverID)])
        if let f = results.first(where: { !$0.ok }) { error = f.error; return }
        dismiss()
    }
}
