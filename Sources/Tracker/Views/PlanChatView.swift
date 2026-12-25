import PhotosUI
import SwiftUI
import TrackerCore

/// Talk to Claude about the plan: "move the gym to 6pm tomorrow", "free up the afternoon".
/// Claude replies with a list of changes; nothing happens until you tap Apply.
struct PlanChatView: View {
    private struct AttachedPhoto { let data: Data; let image: UIImage }

    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    /// Photos sent since the app was opened. They are not saved.
    @State private var photos: [UUID: AttachedPhoto] = [:]
    @State private var confirmClear = false
    @State private var shown = false
    @State private var input = ""
    @State private var planDate = ""
    @State private var dictation = DictationService()
    @State private var photo: AttachedPhoto?
    @State private var takingPhoto = false
    @State private var choosingPhoto = false
    @State private var pickedItem: PhotosPickerItem?
    @FocusState private var focused: Bool

    private var messages: [PlanChatMessage] { model.chat.messages }
    private var sending: Bool { model.chat.waiting != nil }

    private let suggestions = [
        "Move the gym to 6pm tomorrow",
        "Free up 2–4pm this afternoon",
        "Add a 30 min walk after lunch",
        "Make today lighter — I'm tired",
        "Raise my lat pulldown by 2kg",
        "Every Tuesday, start dinner at 7:30pm",
        "Get me to bed by 11 and up at 6 tomorrow",
        "Add 'call plumber' to my tasks for Friday",
    ]
    private let ruleSuggestion = "Remember: leave at least 1 h 30 min between a meal and the gym"

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                contextBar
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            if messages.isEmpty { emptyState }
                            ForEach(Array(messages.enumerated()), id: \.element.id) { index, m in
                                VStack(spacing: 12) {
                                    if model.chat.startsDay(at: index) { dayHeader(m.sentAt) }
                                    MessageView(message: m, photo: photos[m.id]?.image, retry: retryAction(m),
                                                apply: { Task { await model.applyProposal(m.id) } },
                                                dismiss: { model.editChat { $0.dismiss(m.id) } })
                                }
                                .id(m.id)
                            }
                            if sending { HStack { ProgressView(); Text("Thinking…").font(.subheadline).foregroundStyle(Theme.dim); Spacer() }.padding(.horizontal) }
                        }
                        .padding(16)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .contentShape(Rectangle())
                    .onTapGesture { focused = false }
                    .onChange(of: messages.last?.id) { _, last in
                        if let last { withAnimation { proxy.scrollTo(last, anchor: .bottom) } }
                    }
                    .onAppear {
                        guard !shown else { return }   // coming back from another tab keeps your place
                        shown = true
                        if let last = messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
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
                    if !messages.isEmpty {
                        Button { confirmClear = true } label: { Image(systemName: "trash") }.accessibilityLabel("Clear chat")
                    }
                }
            }
            .confirmationDialog("Delete this chat?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Delete chat", role: .destructive) { model.editChat { $0 = PlanChatHistory() }; photos = [:] }
            } message: {
                Text("Changes you already applied stay.")
            }
            .errorBanner()
            .onAppear { if planDate.isEmpty { planDate = defaultDate } }
            .onDisappear { dictation.cancel() }
            .photosPicker(isPresented: $choosingPhoto, selection: $pickedItem, matching: .images)
            .onChange(of: pickedItem) { _, item in
                guard let item else { return }
                pickedItem = nil   // so the same photo can be picked again
                Task { await attach(item) }
            }
            .fullScreenCover(isPresented: $takingPhoto) {
                CameraView { image in
                    takingPhoto = false
                    if let image { Task { await attach(image) } }
                }
                .ignoresSafeArea()
            }
            .onChange(of: scenePhase) { _, phase in if phase == .background { dictation.cancel() } }
        }
    }

    // MARK: pieces

    private func dayHeader(_ date: Date) -> some View {
        let key = DateKey.string(from: date)
        let text = key == model.today ? "Today" : date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
        return Text(text).font(.caption.weight(.semibold)).foregroundStyle(Theme.dim).padding(.top, 8)
    }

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
            if model.supportsPlanPhotos {
                Label("Wrote your day in a notebook? Tap the camera and send a photo of the page.", systemImage: "camera.fill")
                    .font(.subheadline).foregroundStyle(Theme.dim)
            }
            VStack(alignment: .leading, spacing: 8) {
                SectionLabel(text: "Try asking").padding(.top, 8)
                ForEach(suggestions + (model.supportsPlanRules ? [ruleSuggestion] : []), id: \.self) { s in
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
                Label("Planning chat isn't set up on the server.", systemImage: "info.circle")
                    .font(.footnote).foregroundStyle(Theme.amber)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 20)
    }

    private var dictating: Bool { dictation.state != .idle }
    private var canSend: Bool { PlanPhoto.message(typed: input, hasPhoto: photo != nil) != nil && !sending && dictation.state != .finishing }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let photo { attachment(photo) }
            inputRow
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Theme.bg)
    }

    private func attachment(_ photo: AttachedPhoto) -> some View {
        HStack(spacing: 10) {
            Image(uiImage: photo.image).resizable().scaledToFill()
                .frame(width: 52, height: 64).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityLabel("Attached photo")
            Text("Tap send, or add a note first. The photo goes to Claude.").font(.footnote).foregroundStyle(Theme.dim)
            Spacer(minLength: 0)
            Button { self.photo = nil } label: {
                Image(systemName: "xmark.circle.fill").font(.system(size: 24)).foregroundStyle(Theme.dim).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Remove photo")
        }
    }

    private var photoMenu: some View {
        Menu {
            if CameraView.isAvailable {
                Button { focused = false; takingPhoto = true } label: { Label("Take a photo", systemImage: "camera") }
            }
            Button { focused = false; choosingPhoto = true } label: { Label("Choose from Photos", systemImage: "photo.on.rectangle") }
        } label: {
            Image(systemName: "camera.circle.fill").font(.system(size: 38)).foregroundStyle(Color.primary)
        }
        .disabled(sending || dictating)
        .accessibilityLabel("Add a photo of your schedule")
    }

    private var inputRow: some View {
        HStack(alignment: .bottom, spacing: 10) {
            if model.supportsPlanPhotos { photoMenu }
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
    }

    // MARK: actions

    private func attach(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            note("Couldn't open that photo.")
            return
        }
        await attach(image)
    }

    private func attach(_ image: UIImage) async {
        let data = await Task.detached { image.planPhoto() }.value
        guard let data, let small = UIImage(data: data) else {
            note("Couldn't use that photo.")
            return
        }
        photo = AttachedPhoto(data: data, image: small)
    }

    private func toggleDictation() {
        if dictation.state == .listening { Task { await dictation.finish() } }
        else {
            focused = false
            Task {
                await dictation.start(after: input, onText: { input = $0 },
                                      onProblem: { note($0) })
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
        guard !sending, let text = PlanPhoto.message(typed: input, hasPhoto: photo != nil) else { return }
        let sent = photo
        input = ""
        photo = nil
        focused = false
        Task { await send(text, photo: sent) }
    }

    private func send(_ text: String, photo sent: AttachedPhoto? = nil) async {
        let date = planDate.isEmpty ? model.today : planDate
        let m = model.editChat { $0.send(text, date: date, hasPhoto: sent != nil) }
        photos[m.id] = sent
        await model.ask(m, photo: sent?.data)
    }

    /// Nil when the message can't be sent again as it was: its photo is only kept while the app stays open.
    private func retryAction(_ m: PlanChatMessage) -> (() -> Void)? {
        guard m.failure != nil, !m.hadPhoto || photos[m.id] != nil else { return nil }
        return {
            guard !sending, let again = model.editChat({ $0.retry(m.id, today: model.today) }) else { return }
            Task { await model.ask(again, photo: photos[m.id]?.data) }
        }
    }

    private func note(_ text: String) { model.editChat { $0.note(text) } }
}

struct MessageView: View {
    @Environment(AppModel.self) private var model
    let message: PlanChatMessage
    let photo: UIImage?
    let retry: (() -> Void)?
    let apply: () -> Void
    let dismiss: () -> Void

    var body: some View {
        content.contextMenu { copyButton }
    }

    @ViewBuilder private var content: some View {
        switch message.role {
        case .user:
            HStack { Spacer(minLength: 40)
                VStack(alignment: .trailing, spacing: 6) {
                    if let photo {
                        Image(uiImage: photo).resizable().scaledToFit().frame(maxWidth: 220, maxHeight: 260)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .accessibilityLabel("Your photo")
                    }
                    Text(message.text).padding(.horizontal, 14).padding(.vertical, 10)
                        .foregroundStyle(.black).background(Theme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    if message.hadPhoto && photo == nil {
                        Label("Sent with a photo, which isn't kept", systemImage: "camera").font(.caption).foregroundStyle(Theme.dim)
                    }
                    if let failure = message.failure { failed(failure) }
                }
            }
        case .notice:
            Label(message.text, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Theme.amber)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .assistant:
            HStack { assistantCard; Spacer(minLength: 24) }
        }
    }

    private var copyButton: some View {
        Button { UIPasteboard.general.string = message.text; Haptics.tick() } label: { Label("Copy", systemImage: "doc.on.doc") }
    }

    private func failed(_ reason: String) -> some View {
        VStack(alignment: .trailing, spacing: 4) {
            Label(reason, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Theme.amber)
            if message.hadPhoto && retry == nil {
                Text("To try again, add the photo and send it again.").font(.footnote).foregroundStyle(Theme.dim)
            }
            HStack(spacing: 20) {
                copyButton
                if let retry { Button(action: retry) { Label("Retry", systemImage: "arrow.clockwise") } }
            }
            .font(.subheadline.weight(.semibold)).buttonStyle(.borderless).frame(minHeight: 44)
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
            case .applying:
                HStack(spacing: 8) { ProgressView(); Text("Applying…").font(.subheadline).foregroundStyle(Theme.dim) }
            case .expired:
                Label("Not applied. The app was closed since, so ask again if you still want this.", systemImage: "clock.arrow.circlepath")
                    .font(.subheadline).foregroundStyle(Theme.dim)
            case .unknown:
                Label("The app closed while applying this. Check your plan to see whether it was saved.", systemImage: "questionmark.circle")
                    .font(.subheadline).foregroundStyle(Theme.amber)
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
