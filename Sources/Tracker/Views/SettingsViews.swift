import ActivityKit
import SwiftUI
import TrackerCore
import UIKit
import UserNotifications

// One screen for each settings row in the More tab.

/// The look every settings screen shares.
private struct SettingsForm<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        Form {
            Group { content }.listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle(title)
        .errorBanner()
    }
}

struct NotificationsView: View {
    @Environment(AppModel.self) private var model
    @State private var notif = NotificationSettings()
    @State private var reviewTime = Date()
    @State private var authStatus: UNAuthorizationStatus = .notDetermined

    var body: some View {
        SettingsForm(title: "Notifications") {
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
            } footer: {
                Text("Work, sleep and other long blocks always notify, unless the Lock Screen widget replaces them. Planned on this phone from your schedule, so they work without a server push. They refresh whenever you open the app or tick something, and in the background when iOS allows.\nLast background refresh: \(BackgroundRefreshService.lastRun?.formatted(date: .abbreviated, time: .shortened) ?? "not yet").")
            }
        }
        .task {
            notif = model.notificationSettings
            reviewTime = TimeOfDay(minutes: notif.endOfDayMinutes).asDate(on: model.today)
            authStatus = await NotificationService.shared.authorizationStatus()
        }
        .onChange(of: notif) { _, v in model.updateNotificationSettings(v) }
        .onChange(of: reviewTime) { _, v in notif.endOfDayMinutes = TimeOfDay(date: v).minutes }
    }
}

struct LockScreenWidgetView: View {
    @Environment(AppModel.self) private var model
    @State private var widgetStatus = WidgetService.Status.notAdded

    var body: some View {
        SettingsForm(title: "Lock Screen widget") {
            Section {
                LabeledContent("Status") { Text(widgetStatusText).foregroundStyle(widgetStatus == .working ? Theme.green : Theme.amber) }
                Toggle("Replaces block reminders", isOn: Binding(get: { model.widgetReplacesReminders }, set: { model.setWidgetReplacesReminders($0) }))
            } footer: {
                Text("Shows what's on now and what's next. To add it, touch and hold the Lock Screen, tap Customise, then the area under the clock, and choose Tracker. Once it is working, block reminders stop; bedtime and the evening check-in stay. If you remove it, block reminders come back when the app next runs.")
            }
        }
        .task { widgetStatus = await WidgetService.status() }
    }

    private var widgetStatusText: String {
        switch widgetStatus {
        case .notShared: return "Can't share the schedule"
        case .notAdded: return "Not added"
        case .waiting: return "Added, waiting for iOS"
        case .working: return "Working"
        }
    }
}

struct RestTimerView: View {
    @Environment(AppModel.self) private var model
    @State private var report = ""

    var body: some View {
        SettingsForm(title: "Rest timer") {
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
            } footer: {
                Text("To see it, start the test timer and then go to the Home Screen or lock the phone — iOS doesn't show an app's own activity in the island while you're inside that app. Only the rest between gym sets shows here. When a rest ends with the phone locked it says the rest is over, and goes away when you open the app.")
            }
        }
    }
}

struct AppleHealthView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmEraseHealth = false

    var body: some View {
        SettingsForm(title: "Apple Health") {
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
            } footer: {
                Text(model.supportsHealthData
                     ? "Copies sleep, workouts, steps, active energy, exercise minutes, resting heart rate and heart rate variability to your own server when you open the app, starting with the last 90 days. Insights compares them with your schedule and gym log. Tracker never changes Apple Health, and the planning chat doesn't see this data."
                     : "Needs a newer version of the tracker server.")
            }
        }
        .confirmationDialog("Erase the copy on your server? Apple Health keeps everything, and copying is turned off.", isPresented: $confirmEraseHealth, titleVisibility: .visible) {
            Button("Erase", role: .destructive) { Task { await model.eraseHealthData() } }
        }
    }
}

struct SiriView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SettingsForm(title: "Siri to-dos") {
            Section {
                Toggle("Import from Reminders", isOn: Binding(get: { model.reminderImportEnabled }, set: { on in Task { await model.setReminderImport(on) } }))
                    .disabled(!model.supportsReminderImport)
                if let problem = model.reminderImportProblem { Text(problem).font(.caption).foregroundStyle(Theme.amber) }
            } footer: {
                Text(model.supportsReminderImport
                     ? "Make lists called “To Do” and “Groceries” in the Reminders app, then say “Hey Siri, add call mum to my To Do list” or “add milk to my Groceries list”. They become to-dos here when you next open the app, with groceries in their own section. They are then removed from Reminders, including any already in those lists. One with a date stays until that has passed, so it can still alert you, and a repeating one always stays. Other lists are never touched."
                     : "Needs a newer version of the tracker server.")
            }
        }
    }
}

struct AboutView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SettingsForm(title: "About") {
            Section {
                LabeledContent("Today") { Text(model.today) }
                LabeledContent("Server") { Text(AppModel.server).lineLimit(1).truncationMode(.middle) }
                LabeledContent("Planning chat") {
                    Image(systemName: model.supportsPlanChat ? "checkmark.circle.fill" : "minus.circle")
                        .foregroundStyle(model.supportsPlanChat ? Theme.green : Theme.dim)
                        .accessibilityLabel(model.supportsPlanChat ? "Available" : "Not available")
                }
            }
        }
    }
}
