import SwiftUI
import TrackerCore

struct TasksView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("tasksBySection") private var bySection = true
    @State private var editing: TodoTarget?
    @State private var showDone = false
    @State private var naming: SectionNaming?
    @State private var sectionName = ""
    @State private var deleting: TodoSection?

    enum TodoTarget: Identifiable {
        case new(sectionId: Int)
        case edit(Todo)
        var id: String { switch self { case .new: return "new"; case .edit(let t): return "edit-\(t.id)" } }
    }

    enum SectionNaming {
        case new
        case rename(TodoSection)
        var title: String { switch self { case .new: return "New section"; case .rename: return "Rename section" } }
    }

    private var groups: [TodoGroup] {
        bySection && !model.todoSections.isEmpty
            ? TodoGroup.bySection(model.todos, sections: model.todoSections)
            : TodoGroup.byDate(model.todos, today: model.today)
    }

    private var isNaming: Binding<Bool> { Binding(get: { naming != nil }, set: { if !$0 { naming = nil } }) }
    private var isDeleting: Binding<Bool> { Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }) }

    var body: some View {
        let groups = self.groups
        let done = model.todos.filter(\.done)

        NavigationStack {
            List {
                ForEach(groups) { groupSection($0) }
                if !done.isEmpty {
                    Section {
                        DisclosureGroup("Done (\(done.count))", isExpanded: $showDone) {
                            ForEach(done) { row($0) }
                        }
                    }
                    .listRowBackground(Theme.card)
                }
                if groups.isEmpty && done.isEmpty {
                    ContentUnavailableView("Nothing to do", systemImage: "checkmark.circle", description: Text("Add a task, or ask the Plan tab."))
                        .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Tasks")
            .toolbar {
                if model.supportsTodoSections { ToolbarItem(placement: .topBarLeading) { sectionMenu } }
                ToolbarItem(placement: .topBarTrailing) { Button { editing = .new(sectionId: TodoSection.none) } label: { Image(systemName: "plus") }.accessibilityLabel("Add task") }
            }
            .refreshable { await model.loadTodos() }
            .sheet(item: $editing) { target in
                switch target {
                case .new(let id): TodoEditor(todo: nil, sectionId: id)
                case .edit(let t): TodoEditor(todo: t)
                }
            }
            .alert(naming?.title ?? "", isPresented: isNaming, presenting: naming) { n in
                TextField("Name", text: $sectionName)
                Button("Cancel", role: .cancel) {}
                Button("Save") { saveName(n) }
            }
            .confirmationDialog("Delete “\(deleting?.name ?? "")”?", isPresented: isDeleting, titleVisibility: .visible, presenting: deleting) { s in
                Button("Delete section", role: .destructive) { Task { await model.deleteTodoSection(s) } }
            } message: { _ in
                Text("Its tasks stay in your list, without a section.")
            }
            .errorBanner()
        }
    }

    private func groupSection(_ group: TodoGroup) -> some View {
        Section {
            ForEach(group.todos) { t in
                row(t).contextMenu { moveMenu(t) }
            }
            if group.todos.isEmpty { Text("No tasks").font(.subheadline).foregroundStyle(Theme.dim) }
        } header: {
            HStack(spacing: 4) {
                SectionLabel(text: group.title, color: group.kind == .overdue ? Theme.red : .primary)
                Spacer()
                Text("\(group.todos.count)").font(.subheadline.monospacedDigit()).foregroundStyle(Theme.dim)
                if let s = group.section { sectionButtons(s) }
            }
        }
        .listRowBackground(Theme.card)
    }

    @ViewBuilder private func sectionButtons(_ s: TodoSection) -> some View {
        Button { editing = .new(sectionId: s.id) } label: { Image(systemName: "plus").frame(width: 40, height: 40).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.accent)
            .accessibilityLabel("Add task to \(s.name)")
        Menu {
            Button { startNaming(.rename(s)) } label: { Label("Rename", systemImage: "pencil") }
            if model.todoSections.first != s { Button { Task { await model.moveTodoSection(s, by: -1) } } label: { Label("Move up", systemImage: "arrow.up") } }
            if model.todoSections.last != s { Button { Task { await model.moveTodoSection(s, by: 1) } } label: { Label("Move down", systemImage: "arrow.down") } }
            Button(role: .destructive) { deleting = s } label: { Label("Delete section", systemImage: "trash") }
        } label: {
            Image(systemName: "ellipsis").frame(width: 32, height: 40).contentShape(Rectangle())
        }
        .foregroundStyle(Theme.accent)
        .accessibilityLabel("\(s.name) options")
    }

    /// Long-press on a task: put it in another section.
    @ViewBuilder private func moveMenu(_ t: Todo) -> some View {
        ForEach(model.todoSections.filter { $0.id != t.sectionId }) { s in
            Button { Task { await model.updateTodo(t, sectionId: s.id) } } label: { Label("Move to \(s.name)", systemImage: "folder") }
        }
        if t.sectionId != nil {
            Button { Task { await model.updateTodo(t, sectionId: TodoSection.none) } } label: { Label("Remove from section", systemImage: "folder.badge.minus") }
        }
    }

    private var sectionMenu: some View {
        Menu {
            Button { startNaming(.new) } label: { Label("New section", systemImage: "folder.badge.plus") }
            if !model.todoSections.isEmpty {
                Picker("Group by", selection: $bySection) {
                    Text("Group by section").tag(true)
                    Text("Group by due date").tag(false)
                }
            }
        } label: { Image(systemName: "ellipsis.circle") }
        .accessibilityLabel("Sections")
    }

    private func startNaming(_ n: SectionNaming) {
        if case .rename(let s) = n { sectionName = s.name } else { sectionName = "" }
        naming = n
    }

    private func saveName(_ n: SectionNaming) {
        let name = String(sectionName.trimmingCharacters(in: .whitespaces).prefix(TodoSection.maxNameLength))
        guard !name.isEmpty else { return }
        Task {
            switch n {
            case .new:
                await model.addTodoSection(name: name)
                bySection = true
            case .rename(let s): await model.renameTodoSection(s, to: name)
            }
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
    @State var sectionId = TodoSection.none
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
                    if model.supportsTodoSections && !model.todoSections.isEmpty {
                        Section {
                            Picker("Section", selection: $sectionId) {
                                Text("None").tag(TodoSection.none)
                                ForEach(model.todoSections) { Text($0.name).tag($0.id) }
                            }
                        }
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
                title = t.title; priority = t.priority; sectionId = t.sectionId ?? TodoSection.none
                if let d = t.due, let date = DateKey.date(from: d) { hasDue = true; due = date }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.bg)
    }

    private func save() async {
        let text = title.trimmingCharacters(in: .whitespaces)
        let dueKey = hasDue ? DateKey.string(from: due) : nil
        if let t = todo {
            let moved = sectionId != (t.sectionId ?? TodoSection.none)
            await model.updateTodo(t, title: text, due: dueKey ?? "", priority: priority, sectionId: moved ? sectionId : nil)
        } else {
            await model.addTodo(title: text, due: dueKey, priority: priority, sectionId: sectionId == TodoSection.none ? nil : sectionId)
        }
    }
}
