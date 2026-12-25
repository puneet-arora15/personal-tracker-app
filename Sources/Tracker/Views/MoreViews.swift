import ActivityKit
import SwiftUI
import TrackerCore
import UIKit
import UserNotifications

struct MoreView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmSignOut = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { LogView() } label: { IconLabel(title: "Activity log", icon: "list.bullet", color: Theme.blue) }
                    NavigationLink { SettingsView() } label: { IconLabel(title: "Settings", icon: "gearshape.fill", color: Theme.accent) }
                    if model.supportsPlanRules { NavigationLink { RulesView() } label: { IconLabel(title: "My rules", icon: "list.star", color: Theme.accent) } }
                    NavigationLink { SleepView() } label: { IconLabel(title: "Bedtime and alarm", icon: "bed.double.fill", color: Theme.blue) }
                    NavigationLink { DevicesView() } label: { IconLabel(title: "Devices", icon: "iphone", color: Theme.purple) }
                }
                .listRowBackground(Theme.card)
                Section {
                    ActionRow(title: "Sign out", icon: "rectangle.portrait.and.arrow.right", role: .destructive) { confirmSignOut = true; return nil }
                }
                .listRowBackground(Theme.card)
            }
            .confirmationDialog("Sign out of this phone?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) { Task { await model.signOut() } }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("More")
            .errorBanner()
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
                    Button { shift(-7) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Previous week")
                    Spacer()
                    Text(rangeText).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Color.primary)
                    Spacer()
                    Button { shift(7) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("Next week").disabled(weekStart >= DateKey.weekStart(of: model.today))
                }.buttonStyle(PressableStyle()).foregroundStyle(Theme.accent)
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
    @State private var notif = NotificationSettings()
    @State private var reviewTime = Date()
    @State private var authStatus: UNAuthorizationStatus = .notDetermined
    @State private var report = ""
    @State private var confirmEraseHealth = false
    @State private var widgetStatus = WidgetService.Status.notAdded

    var body: some View {
        Form {
            Group {
                Section("Server") {
                    capability("Planning chat", model.supportsPlanChat)
                }

                Section {
                    Toggle("Notifications", isOn: $notif.enabled)
                    if authStatus == .denied {
                        Label("Turned off in iOS Settings", systemImage: "bell.slash").foregroundStyle(Theme.amber)
                    } else if authStatus == .notDetermined {
                        ActionRow(title: "Allow notifications") {
                            _ = await NotificationService.shared.requestPermission()
                            authStatus = await NotificationService.shared.authorizationStatus()
                            model.scheduleSync()
                            return nil
                        }
                    }
                    Toggle("Heads-up before each block", isOn: $notif.blockStarts)
                    Stepper("Lead time: \(notif.leadMinutes == 0 ? "at the start" : "\(notif.leadMinutes) min")", value: $notif.leadMinutes, in: 0...30, step: 5)
                    Toggle("Include short blocks with nothing to tick", isOn: $notif.includeEmptyBlocks)
                    Toggle("Evening check-in", isOn: $notif.endOfDay)
                    if notif.endOfDay { DatePicker("Check-in time", selection: $reviewTime, displayedComponents: .hourAndMinute) }
                    ActionRow(title: "Send a test notification") {
                        guard await NotificationService.shared.requestPermission() else { return .problem("Off in iOS Settings") }
                        await NotificationService.shared.scheduleTest()
                        return .done("Arrives in 5 seconds")
                    }
                } header: { Text("Notifications") } footer: {
                    Text("Work, sleep and other long blocks always notify, unless the Lock Screen widget replaces them. Planned on this phone from your schedule, so they work without a server push. They refresh whenever you open the app or tick something, and in the background when iOS allows.\nLast background refresh: \(BackgroundRefreshService.lastRun?.formatted(date: .abbreviated, time: .shortened) ?? "not yet").")
                }

                Section {
                    LabeledContent("Status") { Text(widgetStatusText).foregroundStyle(widgetStatus == .working ? Theme.green : Theme.amber) }
                    Toggle("Replaces block reminders", isOn: Binding(get: { model.widgetReplacesReminders }, set: { model.setWidgetReplacesReminders($0) }))
                } header: { Text("Lock Screen widget") } footer: {
                    Text("Shows what's on now and what's next. To add it, touch and hold the Lock Screen, tap Customise, then the area under the clock, and choose Tracker. Once it is working, block reminders stop; bedtime and the evening check-in stay. If you remove it, block reminders come back when the app next runs.")
                }

                Section {
                    Toggle("Rest timer in the Dynamic Island", isOn: Binding(get: { model.liveActivityEnabled }, set: { model.setLiveActivity($0) }))
                    LabeledContent("iOS permission") { Text(ActivityAuthorizationInfo().areActivitiesEnabled ? "On" : "Off").foregroundStyle(ActivityAuthorizationInfo().areActivitiesEnabled ? Theme.green : Theme.amber) }
                    if let e = LiveActivityService.shared.lastError { Text(e).font(.caption).foregroundStyle(Theme.red).textSelection(.enabled) }
                    LabeledContent("Activity now") { Text(LiveActivityService.shared.lastSummary).lineLimit(1) }
                    ActionRow(title: "Refresh now") {
                        await model.syncSystemSurfaces()
                        return LiveActivityService.shared.lastError == nil ? .done("Refreshed") : .problem("See the error above")
                    }
                    ActionRow(title: "Test: 20 s rest timer") { model.startRest(label: "Test", seconds: 20); return .done("Started") }
                    ActionRow(title: "Diagnose Live Activity") { report = await LiveActivityService.shared.diagnose(); return .done("Report below") }
                    if !report.isEmpty {
                        Text(report).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                        ActionRow(title: "Copy report") { UIPasteboard.general.string = report; return .done("Copied") }
                    }
                    ActionRow(title: "Stop Live Activity", role: .destructive) { await LiveActivityService.shared.end(); return .done("Stopped") }
                } header: { Text("Dynamic Island") } footer: {
                    Text("To see it, start the test timer and then go to the Home Screen or lock the phone — iOS doesn't show an app's own activity in the island while you're inside that app. Only the rest between gym sets shows here. When a rest ends with the phone locked it says the rest is over, and goes away when you open the app.")
                }

                Section {
                    Toggle("Import from Reminders", isOn: Binding(get: { model.reminderImportEnabled }, set: { on in Task { await model.setReminderImport(on) } }))
                        .disabled(!model.supportsReminderImport)
                    if let problem = model.reminderImportProblem { Text(problem).font(.caption).foregroundStyle(Theme.amber) }
                } header: { Text("Siri") } footer: {
                    Text(model.supportsReminderImport
                         ? "Make lists called “To Do” and “Groceries” in the Reminders app, then say “Hey Siri, add call mum to my To Do list” or “add milk to my Groceries list”. They become to-dos here when you next open the app, with groceries in their own section. They are then removed from Reminders, including any already in those lists. One with a date stays until that has passed, so it can still alert you, and a repeating one always stays. Other lists are never touched."
                         : "Needs a newer version of the tracker server.")
                }

                healthSection

                Section("About") {
                    LabeledContent("Today") { Text(model.today) }
                    LabeledContent("Server") { Text(AppModel.server).lineLimit(1).truncationMode(.middle) }
                }
            }
            .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Settings")
        .confirmationDialog("Erase the copy on your server? Apple Health keeps everything, and copying is turned off.", isPresented: $confirmEraseHealth, titleVisibility: .visible) {
            Button("Erase", role: .destructive) { Task { await model.eraseHealthData() } }
        }
        .task {
            notif = model.notificationSettings
            reviewTime = TimeOfDay(minutes: notif.endOfDayMinutes).asDate(on: model.today)
            authStatus = await NotificationService.shared.authorizationStatus()
            widgetStatus = await WidgetService.status()
        }
        .onChange(of: notif) { _, v in model.updateNotificationSettings(v) }
        .onChange(of: reviewTime) { _, v in notif.endOfDayMinutes = TimeOfDay(date: v).minutes }
        .errorBanner()
    }

    private var healthSection: some View {
        Section {
            Toggle("Copy from Apple Health", isOn: Binding(get: { model.healthSyncEnabled }, set: { on in Task { await model.setHealthSync(on) } }))
                .disabled(!model.supportsHealthData)
            if let problem = model.healthSyncProblem { Text(problem).font(.caption).foregroundStyle(Theme.amber) }
            if model.healthSyncing {
                LabeledContent("Last copied") { Text("Copying…") }
            } else if let last = model.lastHealthCopy {
                LabeledContent("Last copied") { Text(last.formatted(date: .abbreviated, time: .shortened)) }
            }
            if model.supportsHealthData {
                ActionRow(title: "Erase health data from the server", role: .destructive) { confirmEraseHealth = true; return nil }
            }
        } header: { Text("Apple Health") } footer: {
            Text(model.supportsHealthData
                 ? "Copies sleep, workouts, steps, active energy, exercise minutes, resting heart rate and heart rate variability to your own server when you open the app, starting with the last 90 days. Insights compares them with your schedule and gym log. Tracker never changes Apple Health, and the planning chat doesn't see this data."
                 : "Needs a newer version of the tracker server.")
        }
    }

    private var widgetStatusText: String {
        switch widgetStatus {
        case .notShared: return "Can't share the schedule"
        case .notAdded: return "Not added"
        case .waiting: return "Added, waiting for iOS"
        case .working: return "Working"
        }
    }

    private func capability(_ name: String, _ on: Bool) -> some View {
        LabeledContent(name) { Image(systemName: on ? "checkmark.circle.fill" : "minus.circle").foregroundStyle(on ? Theme.green : Theme.dim) }
    }
}
