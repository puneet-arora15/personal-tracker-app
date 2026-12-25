import SwiftUI
import TrackerCore

/// Offers to go through older tasks, at most once a day.
struct CatchUpCard: View {
    let count: Int
    let open: () -> Void
    let notNow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(count == 1 ? "1 task from earlier" : "\(count) tasks from earlier").font(.system(.headline, design: .rounded))
                Text("Decide one at a time: today, later or drop.").font(.subheadline).foregroundStyle(Theme.dim)
            }
            HStack(spacing: 10) {
                Button("Sort them", action: open).buttonStyle(PrimaryButtonStyle())
                Button("Not today", action: notNow).buttonStyle(SecondaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// Older tasks, one at a time.
struct CatchUpView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// The tasks as they were on opening, so Undo knows what to go back to.
    @State private var queue: [Todo] = []
    @State private var choices: [CatchUp.Choice] = []
    @State private var saving: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()
                if choices.count < queue.count {
                    question(queue[choices.count])
                } else {
                    Text("All sorted").font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Button("Close") { dismiss() }.buttonStyle(PrimaryButtonStyle())
                }
                Spacer()
                if !choices.isEmpty {
                    Button { undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward").frame(height: 44) }
                        .buttonStyle(PressableStyle()).foregroundStyle(Theme.accent)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
            .screenBackground()
            .navigationTitle("From earlier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Close") { dismiss() } } }
            .errorBanner()
        }
        .presentationBackground(Theme.bg)
        .onAppear { if queue.isEmpty { queue = CatchUp.tasks(model.todos, today: model.today) } }
        .onDisappear { deleteLastDrop() }
    }

    private func question(_ t: Todo) -> some View {
        VStack(spacing: 24) {
            VStack(spacing: 10) {
                Text("\(choices.count + 1) of \(queue.count)").font(.subheadline.monospacedDigit()).foregroundStyle(Theme.dim)
                Text(t.title).font(.system(.largeTitle, design: .rounded, weight: .bold)).multilineTextAlignment(.center).minimumScaleFactor(0.6)
            }
            VStack(spacing: 10) {
                Button("Today") { choose(.today) }.buttonStyle(PrimaryButtonStyle())
                HStack(spacing: 10) {
                    Button("Tomorrow") { choose(.tomorrow) }.buttonStyle(SecondaryButtonStyle())
                    Button("Later, no date") { choose(.later) }.buttonStyle(SecondaryButtonStyle())
                }
                HStack(spacing: 10) {
                    Button("Already done") { choose(.done) }.buttonStyle(SecondaryButtonStyle())
                    Button("Drop it") { choose(.drop) }.buttonStyle(SecondaryButtonStyle())
                }
            }
        }
    }

    // MARK: choices

    private func choose(_ choice: CatchUp.Choice) {
        guard choices.count < queue.count else { return }
        Haptics.tick()
        deleteLastDrop()
        let t = queue[choices.count]
        choices.append(choice)
        switch choice {
        case .done: save { await model.updateTodo(t, done: true) }
        case .drop: break   // deleted with the next choice or on closing, so that Undo can still keep it
        default:
            let due = CatchUp.due(for: choice, today: model.today)
            save { await model.updateTodo(t, due: due) }
        }
    }

    /// Only the last choice can be undone when it was a drop: earlier drops are already deleted.
    private func undo() {
        guard let choice = choices.popLast() else { return }
        Haptics.tick()
        let t = queue[choices.count]
        switch choice {
        case .drop: break
        case .done: save { await model.updateTodo(t, done: false) }
        default: save { await model.updateTodo(t, due: t.due ?? "") }
        }
        if choices.last == .drop {
            // That one is gone from the server, so there is nothing before this to go back to.
            queue.removeFirst(choices.count)
            choices = []
        }
    }

    private func deleteLastDrop() {
        guard choices.last == .drop else { return }
        let t = queue[choices.count - 1]
        save { await model.deleteTodo(t) }
    }

    /// One after the other, so an undo can't overtake the change it undoes.
    private func save(_ change: @escaping @MainActor () async -> Void) {
        let before = saving
        saving = Task {
            await before?.value
            await change()
        }
    }
}
