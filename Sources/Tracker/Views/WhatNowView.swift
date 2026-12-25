import SwiftUI
import TrackerCore

/// Under the Now card: "What now?" for one task to start, and "I'm behind" for a new plan for the rest of the day.
/// While a timer runs it shows the time left instead.
struct HelpButtons: View {
    @Environment(AppModel.self) private var model

    private var hasTasks: Bool { !WhatNow.candidates(model.todos, sections: model.todoSections).isEmpty }

    var body: some View {
        if let focus = model.focus {
            Button { model.showWhatNow = true } label: {
                HStack {
                    Image(systemName: "timer")
                    Text(focus.title)
                    FocusClock(focus: focus, now: Date())
                }
            }
            .buttonStyle(SecondaryButtonStyle())
        }
        if model.supportsPlanChat || (hasTasks && model.focus == nil) {
            HStack(spacing: 10) {
                if hasTasks && model.focus == nil {
                    Button { model.showWhatNow = true } label: { Label("What now?", systemImage: "scope") }
                }
                if model.supportsPlanChat {
                    Button { model.planRequest = PlanRequest.behind } label: { Label("I'm behind", systemImage: "arrow.triangle.2.circlepath") }
                        .accessibilityHint("Asks Claude for a new plan for the rest of today")
                }
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }
}

private struct FocusClock: View {
    let focus: FocusTimer
    let now: Date
    var body: some View {
        if focus.isOver(at: now) {
            Text("Time's up")
        } else {
            Text(timerInterval: focus.start...focus.end, countsDown: true).monospacedDigit()
        }
    }
}

/// One task at a time: start it, or ask for another.
struct WhatNowView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// Stays on the same task until it is finished or skipped, even when another becomes more urgent.
    @State private var currentID: Int?
    @State private var skipped: Set<Int> = []
    @State private var editing: Todo?
    @State private var working = false

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                VStack(spacing: 20) {
                    Spacer()
                    if let focus = model.focus, let t = focus.todo(in: model.todos) {
                        running(focus, t, now: ctx.date)
                    } else if let t = current(at: ctx.date) {
                        suggestion(t, now: ctx.date)
                    } else {
                        nothingLeft
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
            }
            .screenBackground()
            .navigationTitle("What now?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Close") { dismiss() } } }
            .sheet(item: $editing) { TodoEditor(todo: $0, breakDown: true) }
            .errorBanner()
        }
        .presentationBackground(Theme.bg)
        .onAppear { currentID = model.focus?.todoID ?? pick(at: Date())?.id }
    }

    // MARK: choosing

    private func pick(at now: Date) -> Todo? {
        WhatNow.pick(from: model.todos, sections: model.todoSections, today: model.today,
                     freeMinutes: WhatNow.freeMinutes(plan: model.plan(for: model.today), now: now), skipped: skipped)
    }

    private func current(at now: Date) -> Todo? {
        model.todos.first { $0.id == currentID && !$0.done } ?? pick(at: now)
    }

    private func skip(_ t: Todo) {
        Haptics.tick()
        skipped.insert(t.id)
        currentID = pick(at: Date())?.id
    }

    private func finish(_ t: Todo) {
        guard !working else { return }   // a second tap would tick the next step too
        working = true
        Task {
            await model.finishNextStep(t)
            currentID = model.todos.first { $0.id == t.id && !$0.done }?.id ?? pick(at: Date())?.id
            working = false
        }
    }

    private func start(_ t: Todo) {
        Haptics.tick()
        currentID = t.id
        Task { await model.startFocus(t) }
    }

    // MARK: parts

    private func heading(_ t: Todo) -> some View {
        VStack(spacing: 10) {
            if let step = t.nextStep {
                Text(t.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.dim)
                Text(step.title).font(.system(.largeTitle, design: .rounded, weight: .bold))
                Text("Step \((t.nextStepIndex ?? 0) + 1) of \(t.steps.count)").font(.subheadline).foregroundStyle(Theme.dim)
            } else {
                Text(t.title).font(.system(.largeTitle, design: .rounded, weight: .bold))
            }
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.6)
    }

    private func suggestion(_ t: Todo, now: Date) -> some View {
        VStack(spacing: 20) {
            heading(t)
            if let line = timeLeft(at: now) { Text(line).font(.subheadline).foregroundStyle(Theme.dim) }
            VStack(spacing: 10) {
                Button { start(t) } label: { Label("Start · \(FocusTimer.minutes(for: t)) min", systemImage: "play.fill") }
                    .buttonStyle(PrimaryButtonStyle())
                HStack(spacing: 10) {
                    Button("Not this one") { skip(t) }.buttonStyle(SecondaryButtonStyle())
                    Button("Already done") { finish(t) }.buttonStyle(SecondaryButtonStyle())
                }
                if t.steps.isEmpty && model.supportsStepSuggestions {
                    Button { editing = t } label: { Label("Too big? Break it down", systemImage: "sparkles").font(.subheadline.weight(.semibold)).frame(height: 44) }
                        .buttonStyle(PressableStyle()).foregroundStyle(Theme.accent)
                }
            }
            .disabled(working)
        }
    }

    private func running(_ focus: FocusTimer, _ t: Todo, now: Date) -> some View {
        VStack(spacing: 20) {
            heading(t)
            FocusClock(focus: focus, now: now)
                .font(.system(size: 56, weight: .bold, design: .rounded))
                .foregroundStyle(focus.isOver(at: now) ? Theme.amber : Theme.accent)
            VStack(spacing: 10) {
                Button { finish(t) } label: { Label(t.steps.isEmpty ? "Done" : "Done with this step", systemImage: "checkmark") }
                    .buttonStyle(PrimaryButtonStyle())
                HStack(spacing: 10) {
                    Button("5 more minutes") { Task { await model.extendFocus() } }.buttonStyle(SecondaryButtonStyle())
                    Button("Stop") { Task { await model.stopFocus() } }.buttonStyle(SecondaryButtonStyle())
                }
            }
            .disabled(working)
        }
    }

    private var nothingLeft: some View {
        VStack(spacing: 14) {
            Text(skipped.isEmpty ? "Nothing waiting" : "That's all of them")
                .font(.system(.title, design: .rounded, weight: .bold))
            Text(skipped.isEmpty ? "Every task is done." : "None of them has to be now.")
                .foregroundStyle(Theme.dim)
            if !skipped.isEmpty {
                Button("Show them again") {
                    skipped = []
                    currentID = pick(at: Date())?.id
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
        .multilineTextAlignment(.center)
    }

    /// "25 min until Lunch"
    private func timeLeft(at now: Date) -> String? {
        let plan = model.plan(for: model.today)
        guard let free = WhatNow.freeMinutes(plan: plan, now: now), free > 0, let next = plan?.next(after: now) else { return nil }
        return free < 120 ? "\(free) min until \(next.block.title)" : nil
    }
}
