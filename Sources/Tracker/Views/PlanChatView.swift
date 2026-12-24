import SwiftUI
import TrackerCore

struct ChatMessage: Identifiable, Equatable {
    enum Role { case user, assistant, notice }
    enum Outcome: Equatable { case pending, applied([OpResult]), dismissed }
    let id = UUID()
    var role: Role
    var text: String
    var ops: [PlanOp] = []
    var proposalId: String?
    var outcome: Outcome = .pending
}

/// Talk to Claude about the plan: "move the gym to 6pm tomorrow", "free up the afternoon".
/// Claude replies with a list of changes; nothing happens until you tap Apply.
struct PlanChatView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var messages: [ChatMessage] = []
    @State private var input = ""
    @State private var sending = false
    @State private var planDate = ""
    @State private var dictation = DictationService()
    @FocusState private var focused: Bool

    private let suggestions = [
        "Move the gym to 6pm tomorrow",
        "Free up 2–4pm this afternoon",
        "Add a 30 min walk after lunch",
        "Make today lighter — I'm tired",
        "Raise my lat pulldown by 2kg",
        "Every Tuesday, start dinner at 7:30pm",
        "Add 'call plumber' to my tasks for Friday",
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                contextBar
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            if messages.isEmpty { emptyState }
                            ForEach(messages) { m in MessageView(message: m, apply: { Task { await applyOps(m) } }, dismiss: { dismiss(m) }).id(m.id) }
                            if sending { HStack { ProgressView(); Text("Thinking…").font(.subheadline).foregroundStyle(Theme.dim); Spacer() }.padding(.horizontal) }
                        }
                        .padding(16)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .contentShape(Rectangle())
                    .onTapGesture { focused = false }
                    .onChange(of: messages.count) { _, _ in
                        if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                composer
            }
            .screenBackground()
            .navigationTitle("Plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // The keyboard covers the tab bar, so typing needs an obvious way back to it.
                ToolbarItem(placement: .topBarLeading) {
                    if focused {
                        Button { focused = false } label: { Label("Back", systemImage: "chevron.left").labelStyle(.titleAndIcon) }
                            .accessibilityHint("Closes the keyboard")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if !messages.isEmpty { Button { messages = [] } label: { Image(systemName: "trash") } }
                }
            }
            .errorBanner()
            .onAppear { if planDate.isEmpty { planDate = defaultDate } }
            .onDisappear { dictation.cancel() }
            .onChange(of: scenePhase) { _, phase in if phase == .background { dictation.cancel() } }
        }
    }

    // MARK: pieces

    private var defaultDate: String {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour >= 18 ? DateKey.adding(days: 1, to: model.today) : model.today
    }

    private var contextBar: some View {
        HStack(spacing: 8) {
            Text("Planning").font(.footnote.weight(.semibold)).foregroundStyle(Theme.dim)
            ForEach([model.today, DateKey.adding(days: 1, to: model.today)], id: \.self) { key in
                Button { planDate = key } label: {
                    Text(key == model.today ? "Today" : "Tomorrow").font(.footnote.weight(.bold))
                        .padding(.horizontal, 14).frame(height: 36)
                        .background(planDate == key ? Theme.accent : Theme.card, in: Capsule())
                        .foregroundStyle(planDate == key ? Color.black : Color.primary)
                }.buttonStyle(PressableStyle())
            }
            DatePicker("", selection: dateBinding, displayedComponents: .date).labelsHidden()
            Spacer()
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(Theme.bg)
    }

    private var dateBinding: Binding<Date> {
        Binding(get: { DateKey.date(from: planDate.isEmpty ? model.today : planDate) ?? Date() },
                set: { planDate = DateKey.string(from: $0) })
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "sparkles").font(.system(size: 26, weight: .semibold)).foregroundStyle(.black)
                .frame(width: 60, height: 60).background(Theme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityHidden(true)
            Text("Tell me how you want the day to change").font(.system(.title2, design: .rounded, weight: .bold))
            Text("I'll propose edits to your schedule, tasks, gym plan and repeating week. Nothing changes until you tap Apply.")
                .font(.subheadline).foregroundStyle(Theme.dim)
            Label("Tap the microphone and say everything you need to do. Each thing becomes its own task.", systemImage: "mic.fill")
                .font(.subheadline).foregroundStyle(Theme.dim)
            VStack(alignment: .leading, spacing: 8) {
                SectionLabel(text: "Try asking").padding(.top, 8)
                ForEach(suggestions, id: \.self) { s in
                    Button { Task { await send(s) } } label: {
                        HStack {
                            Text(s).font(.subheadline).multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Image(systemName: "arrow.up.right").font(.caption.weight(.bold)).foregroundStyle(Theme.dim)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 13)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line))
                    }.buttonStyle(PressableStyle())
                }
            }
            if !model.supportsPlanChat {
                Label("Your server doesn't have planning chat yet — messages become tasks for now. See docs/BACKEND_AGENT_README.md.", systemImage: "info.circle")
                    .font(.footnote).foregroundStyle(Theme.amber)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 20)
    }

    private var dictating: Bool { dictation.state != .idle }
    private var canSend: Bool { !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !sending && dictation.state != .finishing }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField(dictation.state == .listening ? "Listening…" : "Ask for a change…", text: $input, axis: .vertical)
                .lineLimit(1...5).focused($focused)
                .disabled(dictating)
                .padding(.vertical, 12)
                .inputBox(focused: focused || dictation.state == .listening, height: nil)
                .onSubmit { submit() }
            Button { toggleDictation() } label: {
                Image(systemName: dictation.state == .listening ? "stop.circle.fill" : "mic.circle.fill").font(.system(size: 38))
                    .foregroundStyle(dictation.state == .listening ? Theme.red : Color.primary)
            }
            .disabled(sending || dictation.state == .starting || dictation.state == .finishing)
            .accessibilityLabel(dictation.state == .listening ? "Stop dictating" : "Dictate")
            Button { submit() } label: {
                Image(systemName: "arrow.up.circle.fill").font(.system(size: 38))
                    .foregroundStyle(canSend ? Theme.accent : Theme.dim)
            }
            .disabled(!canSend)
            .accessibilityLabel("Send")
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Theme.bg)
    }

    // MARK: actions

    private func toggleDictation() {
        if dictation.state == .listening { Task { await dictation.finish() } }
        else {
            focused = false
            Task {
                await dictation.start(after: input, onText: { input = $0 },
                                      onProblem: { messages.append(ChatMessage(role: .notice, text: $0)) })
            }
        }
    }

    private func submit() {
        guard dictating else { return sendInput() }
        Task {
            await dictation.finish()
            sendInput()
        }
    }

    private func sendInput() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return }
        input = ""
        focused = false
        Task { await send(text) }
    }

    private func send(_ text: String) async {
        let history = messages.filter { $0.role != .notice }.suffix(8).map { PlanChatTurn(role: $0.role == .user ? "user" : "assistant", text: $0.text) }
        messages.append(ChatMessage(role: .user, text: text))
        sending = true
        defer { sending = false }
        do {
            let r = try await model.askPlanner(text, date: planDate.isEmpty ? model.today : planDate, history: history)
            messages.append(ChatMessage(role: .assistant, text: r.reply, ops: r.ops, proposalId: r.proposalId))
        } catch APIError.notSupported {
            await fallbackToTasks(text)
        } catch {
            messages.append(ChatMessage(role: .notice, text: error.localizedDescription))
        }
    }

    /// The server has no planning endpoint yet: keep the old behaviour and turn the message into to-dos.
    private func fallbackToTasks(_ text: String) async {
        do {
            let titles = try await model.api?.chatToTodos(text) ?? []
            await model.loadTodos()
            let list = titles.isEmpty ? "I couldn't find a task in that." : "Added to your tasks:\n" + titles.map { "• \($0)" }.joined(separator: "\n")
            messages.append(ChatMessage(role: .assistant, text: list + "\n\n(Schedule changes need the planning endpoint — see docs/BACKEND_AGENT_README.md.)"))
        } catch {
            messages.append(ChatMessage(role: .notice, text: error.localizedDescription))
        }
    }

    private func applyOps(_ m: ChatMessage) async {
        guard let i = messages.firstIndex(where: { $0.id == m.id }) else { return }
        let results = await model.apply(m.ops, proposalId: m.proposalId)
        messages[i].outcome = .applied(results)
    }

    private func dismiss(_ m: ChatMessage) {
        if let i = messages.firstIndex(where: { $0.id == m.id }) { messages[i].outcome = .dismissed }
    }
}

struct MessageView: View {
    @Environment(AppModel.self) private var model
    let message: ChatMessage
    let apply: () -> Void
    let dismiss: () -> Void

    var body: some View {
        switch message.role {
        case .user:
            HStack { Spacer(minLength: 40)
                Text(message.text).padding(.horizontal, 14).padding(.vertical, 10)
                    .foregroundStyle(.black).background(Theme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        case .notice:
            Label(message.text, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Theme.amber)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .assistant:
            HStack { assistantCard; Spacer(minLength: 24) }
        }
    }

    private var assistantCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !message.text.isEmpty { Text(message.text).font(.subheadline) }
            if !message.ops.isEmpty { proposal }
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.line))
    }

    private var proposal: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider().overlay(Theme.line)
            SectionLabel(text: "Proposed changes")
            ForEach(Array(message.ops.enumerated()), id: \.element.id) { index, op in
                HStack(alignment: .top, spacing: 8) {
                    resultIcon(index).frame(width: 18)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(op.describe(blocks: model.days[op.date ?? ""]?.blocks ?? [], todos: model.todos)).font(.subheadline)
                        if let d = op.date, d != model.today { Text(dayText(d)).font(.caption).foregroundStyle(Theme.dim) }
                        if let err = errorText(index) { Text(err).font(.caption).foregroundStyle(Theme.red) }
                        if let note = noteText(index) { Text(note).font(.caption).foregroundStyle(Theme.amber) }
                    }
                }
            }
            switch message.outcome {
            case .pending:
                HStack {
                    Button { apply() } label: { Text("Apply \(message.ops.count) change\(message.ops.count == 1 ? "" : "s")") }
                        .buttonStyle(PrimaryButtonStyle())
                    Button("Dismiss", action: dismiss).buttonStyle(SecondaryButtonStyle()).frame(width: 104)
                }
            case .applied(let results):
                let failed = results.filter { !$0.ok }.count
                Label(failed == 0 ? "Applied" : "\(results.count - failed) applied, \(failed) failed", systemImage: failed == 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(failed == 0 ? Theme.green : Theme.amber)
            case .dismissed:
                Label("Dismissed", systemImage: "xmark.circle").font(.subheadline).foregroundStyle(Theme.dim)
            }
        }
    }

    @ViewBuilder private func resultIcon(_ index: Int) -> some View {
        if case .applied(let results) = message.outcome, let r = results.first(where: { $0.index == index }) {
            Image(systemName: r.ok ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(r.ok ? Theme.green : Theme.red)
        } else {
            Image(systemName: "circle.dashed").foregroundStyle(Theme.dim)
        }
    }

    private func errorText(_ index: Int) -> String? {
        if case .applied(let results) = message.outcome { return results.first { $0.index == index && !$0.ok }?.error }
        return nil
    }

    private func noteText(_ index: Int) -> String? {
        if case .applied(let results) = message.outcome { return results.first { $0.index == index }?.note }
        return nil
    }

    private func dayText(_ key: String) -> String {
        guard let d = DateKey.date(from: key) else { return key }
        return d.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }
}
