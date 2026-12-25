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
    @State private var choosingDay = false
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

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if messages.isEmpty { newChat } else { conversation }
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
                ToolbarItem(placement: .principal) { dayMenu }
                ToolbarItem(placement: .topBarTrailing) {
                    if !messages.isEmpty {
                        Menu {
                            Button(role: .destructive) { confirmClear = true } label: { Label("Delete chat", systemImage: "trash") }
                        } label: { Image(systemName: "ellipsis.circle") }
                            .accessibilityLabel("Chat options")
                    }
                }
            }
            .sheet(isPresented: $choosingDay) { dayPicker }
            .confirmationDialog("Delete this chat?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Delete chat", role: .destructive) { model.editChat { $0 = PlanChatHistory() }; photos = [:] }
            } message: {
                Text("Changes you already applied stay.")
            }
            .errorBanner()
            .onAppear {
                if planDate.isEmpty { planDate = defaultDate }
                sendRequest()
            }
            .onChange(of: model.planRequest) { _, _ in sendRequest() }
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

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 18) {
                    ForEach(Array(messages.enumerated()), id: \.element.id) { index, m in
                        VStack(spacing: 18) {
                            if model.chat.startsDay(at: index) {
                                Text(dayName(DateKey.string(from: m.sentAt))).font(.caption.weight(.semibold)).foregroundStyle(Theme.dim)
                            }
                            PlanMessageView(message: m, photo: photos[m.id]?.image, retry: retryAction(m),
                                            apply: { Task { await model.applyProposal(m.id) } },
                                            dismiss: { model.editChat { $0.dismiss(m.id) } })
                        }
                        .id(m.id)
                    }
                    if sending { working }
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
    }

    private var working: some View {
        HStack(spacing: 8) {
            Image(systemName: "ellipsis").font(.system(size: 22, weight: .bold)).foregroundStyle(Theme.accent)
                .symbolEffect(.variableColor.iterative)
                .accessibilityHidden(true)
            Text("Working on it. You can leave the app.").font(.subheadline).foregroundStyle(Theme.dim)
            Spacer(minLength: 0)
        }
    }

    /// "Today", "Tomorrow", "Yesterday" or "Mon 29 Dec".
    private func dayName(_ key: String) -> String {
        if key == model.today { return "Today" }
        if key == DateKey.adding(days: 1, to: model.today) { return "Tomorrow" }
        if key == DateKey.adding(days: -1, to: model.today) { return "Yesterday" }
        guard let date = DateKey.date(from: key) else { return key }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    private var defaultDate: String {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour >= 18 ? DateKey.adding(days: 1, to: model.today) : model.today
    }

    private var planDay: String { planDate.isEmpty ? model.today : planDate }

    private var dayMenu: some View {
        Menu {
            Button("Today") { planDate = model.today }
            Button("Tomorrow") { planDate = DateKey.adding(days: 1, to: model.today) }
            Button("Another day…") { focused = false; choosingDay = true }
        } label: {
            HStack(spacing: 5) {
                Text("Planning").foregroundStyle(Theme.dim)
                Text(dayName(planDay)).fontWeight(.semibold).foregroundStyle(Color.primary)
                Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(Color.primary)
            }
            .font(.callout)
            .frame(minHeight: 44)
        }
        .accessibilityLabel("Planning \(dayName(planDay)). Change day")
    }

    private var dayPicker: some View {
        VStack(spacing: 12) {
            DatePicker("Day to plan", selection: dateBinding, displayedComponents: .date).datePickerStyle(.graphical)
            Button("Done") { choosingDay = false }.buttonStyle(PrimaryButtonStyle())
        }
        .padding(16)
        .presentationDetents([.medium, .large])
    }

    private var dateBinding: Binding<Date> {
        Binding(get: { DateKey.date(from: planDay) ?? Date() },
                set: { planDate = DateKey.string(from: $0) })
    }

    /// Sits just above the message box, within reach of the thumb.
    private var newChat: some View {
        GeometryReader { space in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("What should change \(dayInSentence)?").font(.system(.title, design: .rounded, weight: .bold))
                    VStack(spacing: 0) {
                        idea("🏋️", "Move the gym to 6 PM")
                        Divider().overlay(Theme.line)
                        idea("🌿", "Make the day lighter")
                        if model.supportsPlanPhotos {
                            Divider().overlay(Theme.line)
                            Menu { photoButtons } label: { ideaRow("📓", "Send a photo of my notebook") }.disabled(dictating)
                        }
                        Divider().overlay(Theme.line)
                        Button { toggleDictation() } label: { ideaRow("✅", "Add tasks by voice") }.buttonStyle(PressableStyle()).disabled(dictating)
                    }
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.line))
                    if !model.supportsPlanChat {
                        Label("Planning chat isn't set up on the server.", systemImage: "info.circle")
                            .font(.footnote).foregroundStyle(Theme.amber)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, minHeight: space.size.height, alignment: .bottomLeading)
                .contentShape(Rectangle())
                .onTapGesture { focused = false }
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var dayInSentence: String {
        let name = dayName(planDay)
        return ["Today", "Tomorrow", "Yesterday"].contains(name) ? name.lowercased() : "on \(name)"
    }

    private func idea(_ emoji: String, _ text: String) -> some View {
        Button { Task { await send(text) } } label: { ideaRow(emoji, text) }.buttonStyle(PressableStyle())
    }

    private func ideaRow(_ emoji: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            EmojiTile(emoji: emoji, size: 38)
            Text(text).font(.callout).foregroundStyle(Color.primary).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private var dictating: Bool { dictation.state != .idle }
    private var canSend: Bool { hasDraft && !sending && dictation.state != .finishing }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let photo { attachment(photo) }
            inputRow
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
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

    @ViewBuilder private var photoButtons: some View {
        if CameraView.isAvailable {
            Button { focused = false; takingPhoto = true } label: { Label("Take a photo", systemImage: "camera") }
        }
        Button { focused = false; choosingPhoto = true } label: { Label("Choose from Photos", systemImage: "photo.on.rectangle") }
    }

    /// Photos, and dictating onto the end of what is already typed.
    private var plusMenu: some View {
        Menu {
            if model.supportsPlanPhotos { photoButtons }
            Button { toggleDictation() } label: { Label("Dictate", systemImage: "mic") }
        } label: {
            Image(systemName: "plus").font(.system(size: 20, weight: .medium)).foregroundStyle(Color.primary).frame(width: 44, height: 44)
        }
        .disabled(sending || dictating)
        .accessibilityLabel("Add a photo or dictate")
    }

    private var hasDraft: Bool { PlanPhoto.message(typed: input, hasPhoto: photo != nil) != nil }

    private var inputRow: some View {
        HStack(alignment: .bottom, spacing: 2) {
            plusMenu
            TextField(dictation.state == .listening ? "Listening…" : "Ask for a change", text: $input, axis: .vertical)
                .lineLimit(1...5).focused($focused)
                .disabled(dictating)
                .padding(.vertical, 11)
                .onSubmit { submit() }
            if dictating || !hasDraft { microphone }
            if hasDraft { sendButton }
        }
        .padding(4)
        .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
            .stroke(focused || dictation.state == .listening ? Theme.accent.opacity(0.5) : Theme.line))
    }

    private var microphone: some View {
        Button { toggleDictation() } label: {
            Image(systemName: dictation.state == .listening ? "stop.circle.fill" : "mic")
                .font(.system(size: dictation.state == .listening ? 28 : 20, weight: .medium))
                .foregroundStyle(dictation.state == .listening ? Theme.red : Color.primary)
                .frame(width: 44, height: 44)
        }
        .disabled(sending || dictation.state == .starting || dictation.state == .finishing)
        .accessibilityLabel(dictation.state == .listening ? "Stop dictating" : "Dictate")
    }

    private var sendButton: some View {
        Button { submit() } label: {
            Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold)).foregroundStyle(.black)
                .frame(width: 36, height: 36).background(canSend ? Theme.accent : Theme.dim, in: Circle())
                .frame(width: 44, height: 44)
        }
        .disabled(!canSend)
        .accessibilityLabel("Send")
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

    /// Sends what another screen asked for, such as "I'm behind" on Today.
    private func sendRequest() {
        guard let text = model.planRequest else { return }
        model.planRequest = nil
        guard !sending else { return }
        planDate = model.today
        Task { await send(text) }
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
        let date = planDay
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
