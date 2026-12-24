import SwiftUI
import TrackerCore
import UIKit

/// One block: its items to tick, the gym log when it is a workout, and an edit button.
struct BlockDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let date: String
    let blockID: String
    @State private var editor: EditorTarget?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let b = model.block(date: date, id: blockID) {
                    VStack(alignment: .leading, spacing: 16) {
                        header(b)
                        if b.isGym, let plan = model.plans[b.gymKey] {
                            GymBlockView(date: date, plan: plan)
                        }
                        let items = b.isGym ? b.items.filter(\.isWater) : b.items
                        if !items.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                SectionLabel(text: b.isGym ? "Also" : "To do").padding(.bottom, 4)
                                ForEach(items) { ItemRow(date: date, item: $0) }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .card()
                        }
                        if !b.tags.isEmpty {
                            HStack { ForEach(b.tags, id: \.tx) { Chip(text: $0.tx, color: tagColor($0.t)) } }
                        }
                    }
                    .padding(16)
                } else {
                    ContentUnavailableView("This block was removed", systemImage: "trash").padding(.top, 60)
                }
            }
            .screenBackground()
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    if let b = model.block(date: date, id: blockID), !b.isBookend {
                        Button { editor = .edit(date: date, block: b) } label: { Label("Edit", systemImage: "pencil") }
                    }
                }
                // Number pads have no return key. Closing the keyboard also saves the field being edited.
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Close keyboard") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .sheet(item: $editor) { BlockEditorView(target: $0) }
            .errorBanner()
        }
        .presentationDetents([.large])
        .presentationBackground(Theme.bg)
    }

    private func header(_ b: Block) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                EmojiTile(emoji: b.emoji, size: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text(b.title).font(.system(.title2, design: .rounded, weight: .bold))
                    Text(b.label).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.dim)
                }
            }
            if !b.note.isEmpty { Text(b.note).font(.subheadline).foregroundStyle(Theme.dim) }
        }
    }

    private func tagColor(_ t: String) -> Color {
        switch t { case "supp": return Theme.amber; case "water": return Theme.blue; case "prep": return Theme.purple; default: return Theme.accent }
    }
}

// MARK: - Gym

struct GymBlockView: View {
    @Environment(AppModel.self) private var model
    let date: String
    let plan: GymPlan

    var body: some View {
        VStack(spacing: 12) {
            if let r = model.rest, r.end > Date() { RestBanner(rest: r) }
            if !plan.note.isEmpty { Text(plan.note).font(.footnote).foregroundStyle(Theme.dim).frame(maxWidth: .infinity, alignment: .leading) }
            ForEach(plan.exercises) { ex in ExerciseCard(date: date, ex: ex) }
            ForEach(plan.allCardio) { c in CardioCard(date: date, cardio: c) }
        }
    }
}

struct RestBanner: View {
    @Environment(AppModel.self) private var model
    let rest: RestState

    var body: some View {
        HStack {
            Image(systemName: "timer").foregroundStyle(Theme.accent)
            Text("Rest").font(.subheadline.weight(.semibold))
            Text(timerInterval: Date()...max(rest.end, Date().addingTimeInterval(1)), countsDown: true)
                .font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit().foregroundStyle(Theme.accent)
            Spacer()
            Button { model.stopRest() } label: {
                Text("Skip").font(.subheadline.weight(.bold)).foregroundStyle(Theme.accent)
                    .padding(.horizontal, 16).frame(height: 40).background(Theme.accent.opacity(0.15), in: Capsule())
            }.buttonStyle(PressableStyle())
        }
        .card(fill: Theme.cardRaised)
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.accent.opacity(0.4), lineWidth: 1.5))
    }
}

struct ExerciseCard: View {
    @Environment(AppModel.self) private var model
    let date: String
    let ex: Exercise
    @State private var open = false
    @State private var note = ""
    @FocusState private var noteFocused: Bool

    var body: some View {
        let sets = (0..<ex.sets).map { model.setData(date: date, ex: ex, index: $0) }
        let allDone = sets.allSatisfy(\.done)
        let hasPR = sets.contains(where: \.isPR)

        VStack(spacing: 0) {
            Button { withAnimation(.snappy) { open.toggle() } } label: {
                HStack(spacing: 12) {
                    TickBox(done: allDone || hasPR, color: hasPR ? Theme.accent : Theme.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ex.name).font(.subheadline.weight(.semibold))
                        Text("\(ex.sets) × \(ex.reps) @ \(InputRules.format(ex.weight)) \(ex.unit)").font(.caption.monospacedDigit()).foregroundStyle(Theme.dim)
                    }
                    Spacer()
                    Text("\(sets.filter(\.done).count)/\(ex.sets)").font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(Theme.dim)
                    Image(systemName: "chevron.down").rotationEffect(.degrees(open ? 180 : 0)).font(.caption).foregroundStyle(Theme.dim)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(ex.name)

            if open {
                VStack(spacing: 10) {
                    HStack {
                        Text("Set").frame(width: 34)
                        Text("Reps").frame(maxWidth: .infinity)
                        Text("Weight (\(ex.unit))").frame(maxWidth: .infinity)
                        Spacer().frame(width: 96)
                    }.font(.system(.caption, design: .rounded, weight: .semibold)).foregroundStyle(Theme.dim)
                    ForEach(0..<ex.sets, id: \.self) { SetRow(date: date, ex: ex, index: $0) }
                    TextField("Notes — form cues, how it felt", text: $note, axis: .vertical)
                        .lineLimit(1...4).font(.footnote).focused($noteFocused)
                        .padding(.vertical, 12).inputBox(focused: noteFocused, height: nil)
                        .onChange(of: noteFocused) { _, f in
                            if !f { Task { await model.saveNote(date: date, exercise: ex.id, note: note) } }
                        }
                }
                .padding(.top, 12)
            }
        }
        .card()
        .onAppear { note = model.days[date]?.gym.notes[ex.id] ?? "" }
    }
}

struct SetRow: View {
    @Environment(AppModel.self) private var model
    let date: String
    let ex: Exercise
    let index: Int
    @State private var reps = ""
    @State private var weight = ""
    @FocusState private var focus: Field?
    enum Field { case reps, weight }

    var body: some View {
        let s = model.setData(date: date, ex: ex, index: index)
        HStack(spacing: 8) {
            Text("\(index + 1)").font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.dim).frame(width: 34)
            field($reps, .reps, highlight: s.reps > ex.reps, label: "Reps set \(index + 1)", pad: .numberPad)
            field($weight, .weight, highlight: s.weight > ex.weight, label: "Weight set \(index + 1)", pad: .decimalPad)
            Button {
                Task { await model.confirmSet(date: date, ex: ex, index: index, reps: repsValue, weight: weightValue) }
            } label: {
                Text(s.done ? "Done" : "Confirm").font(.caption.weight(.bold)).frame(width: 84, height: 44)
                    .foregroundStyle(s.done ? Color.black : Color.primary)
                    .background(s.done ? Theme.green : Theme.cardRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(s.done ? "Set \(index + 1) done" : "Confirm set \(index + 1)")
        }
        .onAppear { load() }
        .onChange(of: reps) { _, v in let c = InputRules.reps(v); if c != v { reps = c } }
        .onChange(of: weight) { _, v in let c = InputRules.weight(v); if c != v { weight = c } }
        .onChange(of: focus) { old, new in if old != nil && new != old { saveIfChanged() } }
    }

    private var repsValue: Int { InputRules.repsValue(reps, plan: ex.reps) }
    private var weightValue: Double { InputRules.weightValue(weight, plan: ex.weight) }

    private func load() {
        let s = model.setData(date: date, ex: ex, index: index)
        reps = String(s.reps)
        weight = InputRules.format(s.weight)
    }

    private func saveIfChanged() {
        let s = model.setData(date: date, ex: ex, index: index)
        if repsValue != s.reps || weightValue != s.weight {
            Task { await model.saveSet(date: date, ex: ex, index: index, reps: repsValue, weight: weightValue) }
        }
    }

    private func field(_ text: Binding<String>, _ f: Field, highlight: Bool, label: String, pad: UIKeyboardType) -> some View {
        TextField("", text: text)
            .keyboardType(pad)
            .multilineTextAlignment(.center)
            .font(.system(.body, design: .rounded, weight: .semibold).monospacedDigit())
            .foregroundStyle(highlight ? Theme.accent : Color.primary)
            .focused($focus, equals: f)
            .frame(height: 44)
            .background(Theme.bg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(highlight ? Theme.accent : Theme.line, lineWidth: 1))
            .accessibilityLabel(label)
    }
}

struct CardioCard: View {
    @Environment(AppModel.self) private var model
    let date: String
    let cardio: Cardio
    @State private var value = ""
    @FocusState private var focused: Bool

    var body: some View {
        let data = model.cardio(date: date, cardio)
        HStack(spacing: 12) {
            TickBox(done: data.done)
            VStack(alignment: .leading, spacing: 2) {
                Text(cardio.name).font(.subheadline.weight(.semibold))
                Text("Target \(cardio.target)").font(.caption).foregroundStyle(Theme.dim)
            }
            Spacer()
            TextField("", text: $value).keyboardType(.decimalPad).multilineTextAlignment(.center).focused($focused)
                .frame(width: 72, height: 44).background(Theme.bg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(cardio.unit).font(.caption).foregroundStyle(Theme.dim)
            Button { Task { await model.toggleCardio(date: date, cardio, actual: actual) } } label: {
                Text(data.done ? "Done" : "Done?").font(.caption.weight(.bold)).padding(.horizontal, 12).frame(height: 44)
                    .foregroundStyle(data.done ? Color.black : Color.primary)
                    .background(data.done ? Theme.green : Theme.cardRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }.buttonStyle(PressableStyle())
        }
        .card()
        .onAppear { value = InputRules.format(data.actual) }
        .onChange(of: value) { _, v in let c = InputRules.distance(v); if c != v { value = c } }
        .onChange(of: focused) { _, f in if !f { Task { await model.saveCardio(date: date, cardio, actual: actual) } } }
    }

    private var actual: Double { InputRules.weightValue(value, plan: cardio.defaultVal) }
}

// MARK: - Weight

struct WeightSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let date: String
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("Weigh-in").font(.system(.title2, design: .rounded, weight: .bold))
                HStack(alignment: .firstTextBaseline) {
                    TextField("0.0", text: $text).keyboardType(.decimalPad).multilineTextAlignment(.center).focused($focused)
                        .font(.system(size: 60, weight: .bold, design: .rounded)).monospacedDigit().frame(width: 200)
                    Text("kg").font(.title3).foregroundStyle(Theme.dim)
                }
                if let avg = model.average7(before: date) {
                    Text("Previous 7-day average \(String(format: "%.1f", avg)) kg").font(.footnote).foregroundStyle(Theme.dim)
                }
                Button("Save") {
                    if let kg = InputRules.bodyWeightValue(text) { Task { await model.saveWeight(date: date, kg: kg); dismiss() } }
                    else { model.report(APIError.server("Enter a weight between 0 and 300 kg", status: 0)) }
                }.buttonStyle(PrimaryButtonStyle()).padding(.horizontal, 20)
                if model.days[date]?.weight != nil {
                    Button { Task { await model.saveWeight(date: date, kg: nil); dismiss() } } label: {
                        Text("Clear this weigh-in").foregroundStyle(Theme.red).frame(maxWidth: .infinity).frame(height: 44)
                    }.buttonStyle(PressableStyle())
                }
                Spacer()
            }
            .padding(.top, 30)
            .frame(maxWidth: .infinity)
            .screenBackground()
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } } }
            .errorBanner()
        }
        .presentationDetents([.medium])
        .presentationBackground(Theme.bg)
        .onAppear {
            if let w = model.days[date]?.weight { text = InputRules.format(w) }
            focused = true
        }
        .onChange(of: text) { _, v in let c = InputRules.bodyWeight(v); if c != v { text = c } }
    }
}
