import SwiftUI
import TrackerCore

/// The rules the Plan chat follows, in the user's own words.
struct RulesView: View {
    @Environment(AppModel.self) private var model
    @State private var draft = ""
    @State private var editing: PlanRule?
    @State private var loading = true

    var body: some View {
        List {
            Section {
                ForEach(model.planRules) { r in
                    Button { editing = r } label: {
                        Text(r.text).multilineTextAlignment(.leading).foregroundStyle(Color.primary)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityHint("Edits the rule")
                    .swipeActions { Button(role: .destructive) { Task { await model.deletePlanRule(r) } } label: { Label("Delete", systemImage: "trash") } }
                }
                if model.planRules.isEmpty {
                    if loading { ProgressView() } else { Text("No rules yet").foregroundStyle(Theme.dim) }
                }
            } footer: {
                Text("The Plan chat checks these before it proposes a change, and tells you when one can't be kept. A new rule doesn't move anything by itself: ask in the Plan tab to fit your week to it. Changes you make by hand aren't checked.")
            }
            .listRowBackground(Theme.card)

            Section {
                TextField("Leave 1 h 30 min between a meal and the gym", text: $draft, axis: .vertical).lineLimit(1...5)
                ActionRow(title: "Add rule", icon: "plus") {
                    guard let text = PlanRule.clean(draft) else { return .problem(draft.count > PlanRule.maxLength ? "At most \(PlanRule.maxLength) characters" : "Type a rule first") }
                    guard await model.addPlanRule(text) else { return .problem("Not saved") }
                    draft = ""
                    return .done("Added")
                }
            } header: { Text("New rule") } footer: {
                Text("You can also tell the Plan chat: “Remember that it takes me 25 minutes to get to the gym”.")
            }
            .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("My rules")
        .task { await model.loadPlanRules(); loading = false }
        .refreshable { await model.loadPlanRules() }
        .sheet(item: $editing) { RuleEditor(rule: $0) }
        .errorBanner()
    }
}

private struct RuleEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let rule: PlanRule
    @State private var text = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Rule", text: $text, axis: .vertical).lineLimit(2...8).listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Edit rule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button("Save") { save() }.fontWeight(.semibold).disabled(PlanRule.clean(text) == nil) }
            }
            .onAppear { text = rule.text }
            .errorBanner()
        }
        .presentationDetents([.medium])
        .presentationBackground(Theme.bg)
    }

    private func save() {
        guard let new = PlanRule.clean(text) else { return }
        Task { if await model.updatePlanRule(rule, text: new) { dismiss() } }
    }
}
