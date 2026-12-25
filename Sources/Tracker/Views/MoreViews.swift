import SwiftUI
import TrackerCore
import UIKit

struct MoreView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmSignOut = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { LogView() } label: { IconLabel(title: "Activity log", icon: "list.bullet", color: Theme.blue) }
                    if model.supportsPlanRules { NavigationLink { RulesView() } label: { IconLabel(title: "My rules", icon: "list.star", color: Theme.accent) } }
                    NavigationLink { SleepView() } label: { IconLabel(title: "Bedtime and alarm", icon: "bed.double.fill", color: Theme.blue) }
                }
                .listRowBackground(Theme.card)
                Section("Reminders and display") {
                    NavigationLink { NotificationsView() } label: { IconLabel(title: "Notifications", icon: "bell.fill", color: Theme.amber) }
                    NavigationLink { LockScreenWidgetView() } label: { IconLabel(title: "Lock Screen widget", icon: "lock.iphone", color: Theme.blue) }
                    NavigationLink { RestTimerView() } label: { IconLabel(title: "Rest timer", icon: "timer", color: Theme.green) }
                }
                .listRowBackground(Theme.card)
                Section("Connected apps") {
                    NavigationLink { AppleHealthView() } label: { IconLabel(title: "Apple Health", icon: "heart.fill", color: Theme.red) }
                    NavigationLink { SiriView() } label: { IconLabel(title: "Siri to-dos", icon: "mic.fill", color: Theme.purple) }
                }
                .listRowBackground(Theme.card)
                Section("Account") {
                    NavigationLink { DevicesView() } label: { IconLabel(title: "Devices", icon: "iphone", color: Theme.purple) }
                    NavigationLink { AboutView() } label: { IconLabel(title: "About", icon: "info.circle.fill", color: Theme.accent) }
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
