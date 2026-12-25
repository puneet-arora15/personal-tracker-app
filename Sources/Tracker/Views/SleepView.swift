import SwiftUI
import TrackerCore

struct SleepView: View {
    @Environment(AppModel.self) private var model
    @State private var sleep = SleepSettings()

    var body: some View {
        Form {
            Group {
                Section {
                    Toggle("Wake-up alarm", isOn: Binding(get: { model.sleepSettings.alarm }, set: { on in Task { await model.setWakeAlarm(on) } }))
                        .disabled(!WakeAlarmService.isSupported)
                    if model.sleepSettings.alarm {
                        LabeledContent("Next alarm") { Text(nextAlarm) }
                    }
                    if let problem = model.wakeAlarmProblem { Text(problem).font(.caption).foregroundStyle(Theme.amber) }
                    Stepper("Ring \(sleep.alarmLead == 0 ? "when the day starts" : "\(sleep.alarmLead) min before")", value: $sleep.alarmLead, in: 0...60, step: 5)
                    ActionRow(title: "Test the alarm") {
                        if let problem = await WakeAlarmService.shared.scheduleTest() { return .problem(problem) }
                        return .done("Rings in 10 seconds")
                    }
                } header: { Text("Wake up") } footer: {
                    Text(WakeAlarmService.isSupported
                         ? "Rings for the first block of each day, through silent mode and Focus, and moves when your plan changes. There is no snooze, and no alarm when nothing starts before noon. Open the app at least once a week to keep the alarms coming. Turn off the alarm in Apple's Sleep Schedule so you don't get two."
                         : "The wake-up alarm needs iOS 26 or later.")
                }

                Section {
                    Toggle("Wind-down reminder", isOn: $sleep.windDown)
                    if sleep.windDown {
                        Stepper("Remind me \(sleep.windDownLead) min before", value: $sleep.windDownLead, in: 5...90, step: 5)
                    }
                    Stepper("Sleep goal: \(goal)", value: $sleep.goalMinutes, in: 300...600, step: 15)
                } header: { Text("Bedtime") } footer: {
                    Text("To change bedtime or wake-up time, ask in the Plan tab, for example “bed by 11 and up at 6 from Monday”. It moves the rest of the day to fit, and the alarm and reminder follow.\nBedtime is the one in your schedule, or earlier when the next day starts too soon for your sleep goal. One you set in the Plan tab is kept as it is. This reminder replaces the one for the Sleep block, and needs notifications to be on in More → Notifications.")
                }
            }
            .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Bedtime and alarm")
        .task { sleep = model.sleepSettings }
        .onChange(of: sleep) { _, v in model.updateSleepSettings(v) }
        .errorBanner()
    }

    private var nextAlarm: String {
        model.nextWakeAlarm?.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()) ?? "none"
    }

    private var goal: String {
        let m = sleep.goalMinutes % 60
        return m == 0 ? "\(sleep.goalMinutes / 60) h" : "\(sleep.goalMinutes / 60) h \(m) min"
    }
}
