import SwiftUI
import TrackerCore

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @State private var openBlock: BlockRef?
    @State private var editor: EditorTarget?
    @State private var freeSlot: FreeSlot?
    @State private var showWeight = false
    @State private var showCatchUp = false
    @AppStorage("catchUpOffered") private var catchUpOffered = ""
    @State private var confirmReset = false

    struct BlockRef: Identifiable, Hashable { let date: String; let blockID: String; var id: String { date + "|" + blockID } }

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    WeekStrip()
                    if let plan = model.plan(for: model.selectedDate) {
                        let isToday = model.selectedDate == model.today
                        TimelineView(.periodic(from: .now, by: 20)) { ctx in
                            VStack(spacing: 20) {
                                if isToday { NowCard(plan: plan, now: ctx.date) { openBlock = BlockRef(date: model.selectedDate, blockID: $0) } }
                                if isToday {
                                    HelpButtons()
                                    if CatchUp.isOffered(model.todos, today: model.today, lastOffered: catchUpOffered) && !showCatchUp {
                                        CatchUpCard(count: CatchUp.tasks(model.todos, today: model.today).count,
                                                    open: { showCatchUp = true }, notNow: { catchUpOffered = model.today })
                                    }
                                }
                                SummaryCard(showWeight: $showWeight)
                                PlannedTodos()
                                BlockTimeline(plan: plan, now: isToday ? ctx.date : nil, open: { openBlock = BlockRef(date: model.selectedDate, blockID: $0) },
                                              openFree: { freeSlot = $0 })
                            }
                        }
                    } else if model.loading.contains(model.selectedDate) {
                        ProgressView().padding(.top, 60)
                    } else {
                        ContentUnavailableView("Couldn't load this day", systemImage: "wifi.exclamationmark",
                                               description: Text("Pull down to try again."))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .screenBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { editor = .new(date: model.selectedDate) } label: { Label("Add block", systemImage: "plus") }
                        Button { showWeight = true } label: { Label("Log weight", systemImage: "scalemass") }
                        if !CatchUp.tasks(model.todos, today: model.today).isEmpty {
                            Button { showCatchUp = true } label: { Label("Sort tasks from earlier", systemImage: "tray.full") }
                        }
                        Divider()
                        Button(role: .destructive) { confirmReset = true } label: { Label("Reset day to template", systemImage: "arrow.counterclockwise") }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .refreshable {
                await model.loadDay(model.selectedDate)
                await model.refreshTodos()
            }
            .sheet(item: $openBlock) { ref in BlockDetailView(date: ref.date, blockID: ref.blockID) }
            .sheet(item: $freeSlot) { FreeTimeView(slot: $0) }
            .sheet(item: $editor) { BlockEditorView(target: $0) }
            .sheet(isPresented: $showCatchUp, onDismiss: { catchUpOffered = model.today }) { CatchUpView() }
            .sheet(isPresented: $model.showWhatNow) { WhatNowView() }
            .sheet(isPresented: $showWeight) { WeightSheet(date: model.selectedDate) }
            .confirmationDialog("Reset this day to the template?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset day", role: .destructive) { Task { await model.apply([PlanOp(.regenerateDay, date: model.selectedDate)]) } }
            } message: { Text("Your edits to this day's blocks are replaced. Ticks stay.") }
            .errorBanner()
            .task(id: model.selectedDate) {
                if model.days[model.selectedDate] == nil { await model.loadDay(model.selectedDate) }
                await model.loadWeightHistory(upTo: model.selectedDate)
            }
            .onChange(of: model.deepLink) { _, link in
                guard let link else { return }
                model.selectedDate = link.date
                if let id = link.blockID { openBlock = BlockRef(date: link.date, blockID: id) }
                model.deepLink = nil
            }
        }
    }

    private var title: String {
        if model.selectedDate == model.today { return "Today" }
        guard let d = DateKey.date(from: model.selectedDate) else { return model.selectedDate }
        return d.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }
}

// MARK: - Week strip

struct WeekStrip: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let weekStart = DateKey.weekStart(of: model.selectedDate)
        let badminton = model.badminton[weekStart] ?? []
        VStack(spacing: 10) {
            HStack {
                Text(monthLabel(weekStart)).font(.system(.subheadline, design: .rounded, weight: .semibold)).foregroundStyle(Theme.dim)
                Spacer()
                if DateKey.weekStart(of: model.today) != weekStart || model.selectedDate != model.today {
                    Button { model.selectedDate = model.today } label: {
                        Text("Today").font(.footnote.weight(.bold)).foregroundStyle(Theme.accent)
                            .padding(.horizontal, 14).frame(height: 36)
                            .background(Theme.accent.opacity(0.15), in: Capsule())
                    }.buttonStyle(PressableStyle())
                }
                arrow("chevron.left", "Previous week", -7)
                arrow("chevron.right", "Next week", 7)
            }
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    let key = DateKey.adding(days: i, to: weekStart)
                    DayChip(key: key, label: DateKey.dayLabels[i], selected: key == model.selectedDate,
                            isToday: key == model.today, badminton: badminton.contains(i)) { model.selectedDate = key }
                }
            }
        }
        .padding(.top, 4)
    }

    private func arrow(_ icon: String, _ label: String, _ days: Int) -> some View {
        Button { shift(days) } label: {
            Image(systemName: icon).font(.footnote.weight(.bold)).foregroundStyle(Theme.accent).frame(width: 36, height: 36).background(Theme.card, in: Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }

    private func shift(_ days: Int) { model.selectedDate = DateKey.adding(days: days, to: model.selectedDate) }

    private func monthLabel(_ weekStart: String) -> String {
        guard let d = DateKey.date(from: weekStart) else { return "" }
        return d.formatted(.dateTime.month(.wide).year())
    }
}

struct DayChip: View {
    let key: String
    let label: String
    let selected: Bool
    let isToday: Bool
    let badminton: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Text(label).font(.system(.caption2, design: .rounded, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7).opacity(selected ? 0.7 : 0.6)
                Text(String(Int(key.suffix(2)) ?? 0)).font(.system(.title3, design: .rounded, weight: .bold))
                Text(badminton ? "🏸" : " ").font(.system(size: 9))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .foregroundStyle(selected ? Color.black : (isToday ? Theme.accent : Color.primary))
            .background(selected ? Theme.accent : Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(isToday && !selected ? Theme.accent.opacity(0.5) : Theme.line, lineWidth: 1))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(label) \(Int(key.suffix(2)) ?? 0)\(badminton ? ", badminton" : "")")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Now card

struct NowCard: View {
    @Environment(AppModel.self) private var model
    let plan: DayPlan
    let now: Date
    let open: (String) -> Void

    var body: some View {
        if let seg = plan.current(at: now) {
            current(seg)
        } else if let next = plan.next(after: now) {
            upcoming(next)
        } else {
            VStack(spacing: 6) {
                Text("🌙").font(.largeTitle)
                Text("That's the day").font(.headline)
                Text("Nothing else scheduled.").font(.subheadline).foregroundStyle(Theme.dim)
            }
            .frame(maxWidth: .infinity).card()
        }
    }

    private func current(_ seg: Segment) -> some View {
        let b = seg.block
        let open3 = b.actionableItems.filter { model.days[plan.date]?.checks[$0.id]?.done != true }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Chip(text: "NOW")
                Text(b.label).font(.caption.monospacedDigit()).foregroundStyle(Theme.dim)
                Spacer()
                if let r = model.rest, r.end > now {
                    Label { Text(timerInterval: now...r.end, countsDown: true).monospacedDigit() } icon: { Image(systemName: "timer") }
                        .font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
                }
            }
            HStack(spacing: 14) {
                EmojiTile(emoji: b.emoji, size: 52)
                Text(b.title).font(.system(.title2, design: .rounded, weight: .bold)).lineLimit(2)
                Spacer()
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(timerInterval: seg.start...max(seg.end, seg.start.addingTimeInterval(1)), countsDown: true)
                    .font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(Theme.accent)
                Text("left").font(.subheadline).foregroundStyle(Theme.dim)
            }
            ProgressView(timerInterval: seg.start...max(seg.end, seg.start.addingTimeInterval(1)), countsDown: false,
                         label: { EmptyView() }, currentValueLabel: { EmptyView() })
                .tint(Theme.accent)

            if b.isGym {
                Button { open(b.id) } label: {
                    Label("Log workout", systemImage: "figure.strengthtraining.traditional")
                }.buttonStyle(PrimaryButtonStyle())
            } else {
                VStack(spacing: 6) {
                    ForEach(open3.prefix(3)) { item in ItemRow(date: plan.date, item: item, compact: true) }
                }
                if open3.count > 3 || open3.isEmpty {
                    Button { open(b.id) } label: {
                        Text(open3.isEmpty ? "All done · details" : "+\(open3.count - 3) more").font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.accent).frame(maxWidth: .infinity, alignment: .leading).frame(height: 40)
                    }.buttonStyle(PressableStyle())
                }
            }
            if let next = plan.next(after: seg.start), next.id != seg.id {
                Divider().overlay(Theme.line)
                HStack {
                    Text("Next").font(.caption.weight(.bold)).foregroundStyle(Theme.dim)
                    Text("\(next.block.emoji) \(next.block.title)").font(.subheadline.weight(.medium)).lineLimit(1)
                    Spacer()
                    Text(next.block.start.display).font(.caption.monospacedDigit()).foregroundStyle(Theme.dim)
                }
            }
        }
        .card(padding: 16, fill: Theme.cardRaised)
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.accent.opacity(0.35), lineWidth: 1.5))
        .onTapGesture { open(b.id) }
    }

    private func upcoming(_ seg: Segment) -> some View {
        Button { open(seg.block.id) } label: { upcomingCard(seg) }.buttonStyle(PressableStyle())
    }

    private func upcomingCard(_ seg: Segment) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Chip(text: "UP NEXT", color: Theme.blue)
            HStack(spacing: 12) {
                EmojiTile(emoji: seg.block.emoji, size: 44)
                Text(seg.block.title).font(.system(.title3, design: .rounded, weight: .bold))
            }
            HStack(spacing: 6) {
                Text("starts in").foregroundStyle(Theme.dim)
                Text(timerInterval: now...max(seg.start, now.addingTimeInterval(1)), countsDown: true).monospacedDigit().foregroundStyle(Theme.blue)
            }.font(.subheadline.weight(.medium))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(fill: Theme.cardRaised)
    }
}

// MARK: - Summary

struct SummaryCard: View {
    @Environment(AppModel.self) private var model
    @Binding var showWeight: Bool

    var body: some View {
        let date = model.selectedDate
        let p = model.progress(for: date)
        let weight = model.days[date]?.weight
        HStack(spacing: 16) {
            ZStack {
                Ring(fraction: p.fraction)
                VStack(spacing: 0) {
                    Text("\(p.percent)%").font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit()
                    Text("done").font(.caption2).foregroundStyle(Theme.dim)
                }
            }
            .frame(width: 96, height: 96)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("\(p.done) of \(p.total)", systemImage: "checkmark.circle").font(.subheadline.weight(.semibold))
                    Spacer()
                }
                HStack {
                    Label(waterText(p), systemImage: "drop.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.blue)
                    Spacer()
                    Button { Task { await model.quickWater(date: date) } } label: {
                        Image(systemName: "plus").font(.footnote.weight(.bold)).foregroundStyle(Theme.blue)
                            .frame(width: 36, height: 36).background(Theme.blue.opacity(0.16), in: Circle())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Add water")
                }
                Button { showWeight = true } label: {
                    HStack {
                        Label(weight.map { "\(InputRules.format($0)) kg" } ?? "Log weight", systemImage: "scalemass").font(.subheadline.weight(.semibold))
                        if let avg = model.average7(before: date) {
                            Text("avg \(String(format: "%.1f", avg))").font(.caption).foregroundStyle(Theme.dim)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.dim).frame(width: 36)
                    }
                }.buttonStyle(PressableStyle())
            }
        }
        .card()
    }

    private func waterText(_ p: DayProgress) -> String {
        let l = Double(p.waterMl) / 1000, t = Double(p.waterTargetMl) / 1000
        return String(format: "%.1f / %.1f L", l, t)
    }
}

// MARK: - To-dos planned for this day

struct PlannedTodos: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let todos = model.todosDue(on: model.selectedDate)
        if !todos.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionLabel(text: "Planned")
                ForEach(todos) { t in
                    HStack(spacing: 12) {
                        Button { Task { await model.updateTodo(t, done: true) } } label: { TickBox(done: false, color: Theme.accent).frame(width: 32, height: 44) }.buttonStyle(PressableStyle())
                            .accessibilityLabel("Mark \(t.title) done")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.title).font(.subheadline.weight(.medium))
                            if let steps = t.stepsLine { Text(steps).font(.caption).foregroundStyle(Theme.dim).lineLimit(1) }
                        }
                        Spacer()
                        if t.priority == "high" { Image(systemName: "flag.fill").font(.footnote).foregroundStyle(Theme.red).accessibilityLabel("High priority") }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }
}

// MARK: - Timeline

struct BlockTimeline: View {
    @Environment(AppModel.self) private var model
    let plan: DayPlan
    let now: Date?
    let open: (String) -> Void
    let openFree: (FreeSlot) -> Void

    var body: some View {
        let entries = plan.entries
        VStack(alignment: .leading, spacing: 4) {
            SectionLabel(text: "Schedule").padding(.bottom, 8)
            ForEach(entries) { entry in
                switch entry {
                case .block(let seg):
                    BlockRow(seg: seg, date: plan.date, now: now, isLast: entry.id == entries.last?.id) { open(seg.block.id) }
                case .free(let slot):
                    FreeRow(slot: slot, isLast: entry.id == entries.last?.id) { openFree(slot) }
                }
            }
        }
    }
}

struct BlockRow: View {
    @Environment(AppModel.self) private var model
    let seg: Segment
    let date: String
    let now: Date?
    let isLast: Bool
    let tap: () -> Void

    private enum Status { case past, current, future }
    private var status: Status {
        guard let now else { return .future }
        if seg.contains(now) { return .current }
        return seg.end <= now ? .past : .future
    }

    var body: some View {
        let b = seg.block
        let d = model.days[date]
        let c = blockCompletion(b, plans: model.plans, checks: d?.checks ?? [:], gym: d?.gym ?? GymDay())
        let complete = c.total > 0 && c.done == c.total

        Button(action: tap) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 0) {
                    Text(startText(b)).font(.system(.caption2, design: .rounded, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(status == .current ? Theme.accent : Theme.dim)
                        .frame(width: 54, alignment: .trailing).padding(.top, 14)
                }
                VStack(spacing: 0) {
                    Circle().fill(dotColor(complete)).frame(width: 10, height: 10).padding(.top, 16)
                    if !isLast { Rectangle().fill(Theme.line).frame(width: 2).frame(maxHeight: .infinity) }
                }
                details(b, done: c.done, total: c.total)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(status == .current ? Theme.cardRaised : Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(status == .current ? Theme.accent.opacity(0.5) : Theme.line, lineWidth: 1))
                    .opacity(status == .past && complete ? 0.55 : 1)
                    .padding(.bottom, 8)
            }
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(b.title), \(b.label)")
    }

    private func details(_ b: Block, done: Int, total: Int) -> some View {
        HStack(spacing: 12) {
            EmojiTile(emoji: b.emoji, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(b.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text(b.label).font(.caption).foregroundStyle(Theme.dim)
                if !b.note.isEmpty && status != .past { Text(b.note).font(.caption).foregroundStyle(Theme.dim).lineLimit(2) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            if total > 0 && done == total {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
            } else if total > 0 {
                Text("\(done)/\(total)").font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(Theme.dim)
            }
        }
    }

    private func startText(_ b: Block) -> String {
        (TimeOfDay.parseLabel(b.label)?.start ?? b.start).display
    }

    private func dotColor(_ complete: Bool) -> Color {
        if complete { return Theme.green }
        switch status {
        case .current: return Theme.accent
        case .past: return Theme.amber.opacity(0.8)
        case .future: return Color.white.opacity(0.25)
        }
    }
}

// MARK: - A tickable item

struct ItemRow: View {
    @Environment(AppModel.self) private var model
    let date: String
    let item: Item
    var compact = false

    var body: some View {
        let state = model.days[date]?.checks[item.id]
        let done = state?.done == true
        let tint = item.isWater ? Theme.blue : Theme.green
        Button {
            guard !item.isReadonly else { return }
            Task { await model.toggleCheck(date: date, item: item) }
        } label: {
            HStack(spacing: 12) {
                TickBox(done: done, color: tint)
                Text(item.label).font(.subheadline).strikethrough(done).foregroundStyle(done ? Theme.dim : Color.primary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 6)
                if let m = item.macro { Text(m).font(.caption2.monospacedDigit()).foregroundStyle(Theme.dim) }
                if done, let ts = state?.timestamp, !ts.isEmpty { Text(ts).font(.caption2.monospacedDigit()).foregroundStyle(tint) }
            }
            .padding(.vertical, compact ? 6 : 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .disabled(item.isReadonly)
        .accessibilityLabel(item.label)
        .accessibilityValue(done ? "done" : "not done")
    }
}
