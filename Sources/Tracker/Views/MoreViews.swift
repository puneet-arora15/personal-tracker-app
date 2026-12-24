import ActivityKit
import SwiftUI
import TrackerCore
import UIKit
import UserNotifications

struct MoreView: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink { LogView() } label: { Label("Activity log", systemImage: "list.bullet.rectangle") }
                NavigationLink { SettingsView() } label: { Label("Settings", systemImage: "gearshape") }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("More")
        }
    }
}

// MARK: - Log

struct LogView: View {
    @Environment(AppModel.self) private var model
    @State private var weekStart = DateKey.weekStart(of: DateKey.string(from: Date()))
    @State private var entries: [LogEntry] = []
    @State private var filter = Filter.all
    @State private var copied = false
    enum Filter: String, CaseIterable { case all = "All", gym = "Gym", other = "Other" }

    var body: some View {
        let shown = entries.filter { filter == .all || (filter == .gym) == $0.isGym }
        List {
            Section {
                HStack {
                    Button { shift(-7) } label: { Image(systemName: "chevron.left") }
                    Spacer()
                    Text(rangeText).font(.subheadline.weight(.semibold).monospacedDigit())
                    Spacer()
                    Button { shift(7) } label: { Image(systemName: "chevron.right") }.disabled(weekStart >= DateKey.weekStart(of: model.today))
                }.buttonStyle(.borderless)
                Picker("Filter", selection: $filter) { ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
            }.listRowBackground(Theme.card)
            Section {
                if shown.isEmpty { Text("No entries yet").foregroundStyle(Theme.dim) }
                ForEach(shown) { e in
                    HStack(alignment: .top, spacing: 8) {
                        Text(e.timestamp).font(.caption.monospacedDigit()).foregroundStyle(Theme.dim).frame(width: 86, alignment: .leading)
                        Text(e.label).font(.footnote)
                        Spacer(minLength: 4)
                        Chip(text: e.type, color: Theme.typeColor(e.type))
                    }
                }
            }.listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Activity log")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { copy(shown) } label: { Label(copied ? "Copied" : "Copy all", systemImage: copied ? "checkmark" : "doc.on.doc") }.disabled(shown.isEmpty)
            }
        }
        .task(id: weekStart) { await load() }
        .refreshable { await load() }
    }

    private var rangeText: String {
        guard let a = DateKey.date(from: weekStart), let b = DateKey.date(from: DateKey.adding(days: 6, to: weekStart)) else { return weekStart }
        return "\(a.formatted(.dateTime.day().month(.abbreviated))) – \(b.formatted(.dateTime.day().month(.abbreviated)))"
    }

    private func shift(_ d: Int) { weekStart = DateKey.adding(days: d, to: weekStart) }

    private func load() async {
        do { entries = try await model.api?.log(weekStart: weekStart) ?? [] } catch { model.report(error) }
    }

    /// Oldest first reads best when pasted into a weekly review.
    private func copy(_ list: [LogEntry]) {
        UIPasteboard.general.string = list.reversed().map { "\($0.timestamp) | \(DateKey.dayLabels[min($0.dow, 6)]) | \($0.type) | \($0.label)" }.joined(separator: "\n")
        copied = true
        Haptics.success()
        Task { try? await Task.sleep(nanoseconds: 2_000_000_000); copied = false }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var url = ""
    @State private var key = ""
    @State private var notif = NotificationSettings()
    @State private var reviewTime = Date()
    @State private var authStatus: UNAuthorizationStatus = .notDetermined
    @State private var connecting = false
    @State private var report = ""

    var body: some View {
        Form {
            Section("Server") {
                TextField("https://tracker.example.com", text: $url).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("API key", text: $key)
                Button { Task { connecting = true; await model.saveConnection(url: url, key: key); connecting = false } } label: {
                    HStack { Text("Save & connect"); if connecting { Spacer(); ProgressView() } }
                }
                capability("Planning chat", model.supportsPlanChat)
                capability("Apply changes on the server", model.supportsPlanApply)
                capability("Block end times", model.capabilities?.has("block-end-times") ?? false)
            }

            Section {
                Toggle("Notifications", isOn: $notif.enabled)
                if authStatus == .denied {
                    Label("Turned off in iOS Settings", systemImage: "bell.slash").foregroundStyle(Theme.amber)
                } else if authStatus == .notDetermined {
                    Button("Allow notifications") { Task { _ = await NotificationService.shared.requestPermission(); authStatus = await NotificationService.shared.authorizationStatus(); model.scheduleSync() } }
                }
                Toggle("Heads-up before each block", isOn: $notif.blockStarts)
                Stepper("Lead time: \(notif.leadMinutes == 0 ? "at the start" : "\(notif.leadMinutes) min")", value: $notif.leadMinutes, in: 0...30, step: 5)
                Toggle("Include blocks with nothing to tick", isOn: $notif.includeEmptyBlocks)
                Toggle("Evening check-in", isOn: $notif.endOfDay)
                if notif.endOfDay { DatePicker("Check-in time", selection: $reviewTime, displayedComponents: .hourAndMinute) }
                Button("Send a test notification") { Task { _ = await NotificationService.shared.requestPermission(); await NotificationService.shared.scheduleTest() } }
            } header: { Text("Notifications") } footer: {
                Text("Planned on this phone from your schedule, so they work without a server push. They refresh whenever you open the app or tick something.")
            }

            Section {
                Toggle("Live Activity (Dynamic Island)", isOn: Binding(get: { model.liveActivityEnabled }, set: { model.setLiveActivity($0) }))
                LabeledContent("iOS permission") { Text(ActivityAuthorizationInfo().areActivitiesEnabled ? "On" : "Off").foregroundStyle(ActivityAuthorizationInfo().areActivitiesEnabled ? Theme.green : Theme.amber) }
                if let e = LiveActivityService.shared.lastError { Text(e).font(.caption).foregroundStyle(Theme.red).textSelection(.enabled) }
                LabeledContent("Activity now") { Text(LiveActivityService.shared.lastSummary).lineLimit(1) }
                Button("Refresh now") { Task { await model.syncSystemSurfaces() } }
                Button("Test: 20 s rest timer") { model.startRest(label: "Test", seconds: 20) }
                Button("Diagnose Live Activity") { Task { report = await LiveActivityService.shared.diagnose() } }
                if !report.isEmpty {
                    Text(report).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                    Button("Copy report") { UIPasteboard.general.string = report }
                }
                Button("Stop Live Activity", role: .destructive) { Task { await LiveActivityService.shared.end() } }
            } header: { Text("Dynamic Island") } footer: {
                Text("To see it, start the test timer and then go to the Home Screen or lock the phone — iOS doesn't show an app's own activity in the island while you're inside that app. Shows what's on now with a live countdown. Starts when you open the app; it updates whenever the app gets to run (opening it, ticking items, the gym rest timer, notification buttons).")
            }

            Section("About") {
                LabeledContent("Today") { Text(model.today) }
                LabeledContent("Server") { Text(model.baseURL).lineLimit(1).truncationMode(.middle) }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Settings")
        .task {
            url = model.baseURL; key = model.apiKey; notif = model.notificationSettings
            reviewTime = TimeOfDay(minutes: notif.endOfDayMinutes).asDate(on: model.today)
            authStatus = await NotificationService.shared.authorizationStatus()
        }
        .onChange(of: notif) { _, v in model.updateNotificationSettings(v) }
        .onChange(of: reviewTime) { _, v in notif.endOfDayMinutes = TimeOfDay(date: v).minutes }
        .errorBanner()
    }

    private func capability(_ name: String, _ on: Bool) -> some View {
        LabeledContent(name) { Image(systemName: on ? "checkmark.circle.fill" : "minus.circle").foregroundStyle(on ? Theme.green : Theme.dim) }
    }
}

// MARK: - First run

struct SetupView: View {
    @Environment(AppModel.self) private var model
    @State private var url = ""
    @State private var key = ""
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            Text("Tracker").font(.system(size: 44, weight: .bold, design: .rounded))
            Text("Connect to your tracker server.").foregroundStyle(Theme.dim)
            VStack(spacing: 12) {
                TextField("https://tracker.example.com", text: $url).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(14).background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                SecureField("API key (TODO_API_KEY)", text: $key)
                    .padding(14).background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            Button {
                Task { busy = true; await model.saveConnection(url: url, key: key); busy = false }
            } label: {
                HStack { if busy { ProgressView().tint(.black) }; Text("Connect").fontWeight(.bold) }.frame(maxWidth: .infinity).frame(height: 48)
            }
            .buttonStyle(.borderedProminent).foregroundStyle(.black).disabled(url.isEmpty || key.isEmpty || busy)
            Spacer()
        }
        .padding(24)
        .screenBackground()
        .onAppear { url = model.baseURL }
        .errorBanner()
    }
}
