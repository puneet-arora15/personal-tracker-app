import SwiftUI
import TrackerCore

struct TasksView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: TodoTarget?
    @State private var showDone = false

    enum TodoTarget: Identifiable {
        case new
        case edit(Todo)
        var id: String { switch self { case .new: return "new"; case .edit(let t): return "edit-\(t.id)" } }
    }

    var body: some View {
        let open = model.todos.filter { !$0.done }
        let today = model.today
        let overdue = open.filter { $0.isOverdue(today: today) }
        let dueToday = open.filter { $0.due == today }
        let upcoming = open.filter { ($0.due ?? "") > today }.sorted { ($0.due ?? "") < ($1.due ?? "") }
        let someday = open.filter { $0.due == nil }
        let done = model.todos.filter(\.done)

        NavigationStack {
            List {
                section("Overdue", overdue, tint: Theme.red)
                section("Today", dueToday)
                section("Upcoming", upcoming)
                section("Someday", someday)
                if !done.isEmpty {
                    Section {
                        DisclosureGroup("Done (\(done.count))", isExpanded: $showDone) {
                            ForEach(done) { row($0) }
                        }
                    }
                    .listRowBackground(Theme.card)
                }
                if open.isEmpty && done.isEmpty {
                    ContentUnavailableView("Nothing to do", systemImage: "checkmark.circle", description: Text("Add a task, or ask the Plan tab."))
                        .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Tasks")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { editing = .new } label: { Image(systemName: "plus") }.accessibilityLabel("Add task") } }
            .refreshable { await model.loadTodos() }
            .sheet(item: $editing) { target in
                switch target {
                case .new: TodoEditor(todo: nil)
                case .edit(let t): TodoEditor(todo: t)
                }
            }
            .errorBanner()
        }
    }

    @ViewBuilder private func section(_ title: String, _ todos: [Todo], tint: Color = .primary) -> some View {
        if !todos.isEmpty {
            Section {
                ForEach(todos) { row($0) }
            } header: {
                HStack {
                    SectionLabel(text: title, color: tint)
                    Spacer()
                    Text("\(todos.count)").font(.subheadline.monospacedDigit()).foregroundStyle(Theme.dim)
                }
            }
            .listRowBackground(Theme.card)
        }
    }

    private func row(_ t: Todo) -> some View {
        HStack(spacing: 12) {
            Button { Task { await model.updateTodo(t, done: !t.done) } } label: { TickBox(done: t.done, color: Theme.accent).frame(width: 32, height: 44) }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(t.done ? "Mark not done" : "Mark done")
            Button { editing = .edit(t) } label: { details(t) }.buttonStyle(PressableStyle())
        }
        .swipeActions { Button(role: .destructive) { Task { await model.deleteTodo(t) } } label: { Label("Delete", systemImage: "trash") } }
    }

    private func details(_ t: Todo) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).multilineTextAlignment(.leading).strikethrough(t.done).foregroundStyle(t.done ? Theme.dim : Color.primary)
                if let due = t.due { Text(dueText(due, overdue: t.isOverdue(today: model.today))).font(.caption).foregroundStyle(t.isOverdue(today: model.today) ? Theme.red : Theme.dim) }
            }
            Spacer()
            if t.priority == "high" { Image(systemName: "flag.fill").font(.footnote).foregroundStyle(Theme.red).accessibilityLabel("High priority") }
        }
        .frame(minHeight: 44)
    }

    private func dueText(_ key: String, overdue: Bool) -> String {
        guard let d = DateKey.date(from: key) else { return key }
        let s = d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        return overdue ? "Overdue · \(s)" : "Due \(s)"
    }
}

struct TodoEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let todo: Todo?
    @State private var title = ""
    @State private var hasDue = false
    @State private var due = Date()
    @State private var priority = "normal"

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section { TextField("What needs doing?", text: $title).font(.headline) }
                    Section {
                        Toggle("Due date", isOn: $hasDue.animation())
                        if hasDue { DatePicker("Due", selection: $due, displayedComponents: .date) }
                    }
                    Section("Priority") {
                        Picker("Priority", selection: $priority) {
                            Text("Low").tag("low"); Text("Normal").tag("normal"); Text("High").tag("high")
                        }.pickerStyle(.segmented)
                    }
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle(todo == nil ? "New task" : "Edit task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button("Save") { Task { await save(); dismiss() } }.fontWeight(.semibold).disabled(title.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
            .onAppear {
                guard let t = todo else { return }
                title = t.title; priority = t.priority
                if let d = t.due, let date = DateKey.date(from: d) { hasDue = true; due = date }
            }
        }
        .presentationDetents([.medium])
        .presentationBackground(Theme.bg)
    }

    private func save() async {
        let text = title.trimmingCharacters(in: .whitespaces)
        let dueKey = hasDue ? DateKey.string(from: due) : nil
        if let t = todo { await model.updateTodo(t, title: text, due: dueKey ?? "", priority: priority) }
        else { await model.addTodo(title: text, due: dueKey, priority: priority) }
    }
}
