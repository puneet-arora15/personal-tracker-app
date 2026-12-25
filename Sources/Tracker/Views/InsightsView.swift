import SwiftUI
import TrackerCore

struct InsightsView: View {
    @Environment(AppModel.self) private var model
    @State private var days = 14
    @State private var stats: Stats?
    @State private var failed: String?
    @State private var health: HealthStats?
    private let ranges: [(String, Int)] = [("7D", 7), ("14D", 14), ("30D", 30), ("90D", 90), ("All", 3650)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    Picker("Range", selection: $days) { ForEach(ranges, id: \.1) { Text($0.0).tag($0.1) } }.pickerStyle(.segmented)
                    if let s = stats { content(s) }
                    else if let failed { ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(failed)) }
                    else { ProgressView().padding(.top, 40) }
                }
                .padding(16)
            }
            .screenBackground()
            .navigationTitle("Insights")
            .task(id: days) { await load() }
            .refreshable { await load() }
        }
    }

    private func load() async {
        guard let api = model.api else { return }
        do { stats = try await api.stats(days: days); failed = nil } catch { failed = error.localizedDescription }
        if model.supportsHealthData, let fresh = try? await api.health(days: days) { health = fresh }
    }

    @ViewBuilder private func content(_ s: Stats) -> some View {
        if let health, !health.isEmpty { healthContent(health) }
        section("Momentum") {
            tiles([(String(s.workouts.thisWeek), "This week"), (String(s.workouts.lastWeek), "Last week"),
                   ("\(s.workouts.streak)d", "Streak"), (s.workouts.daysSinceLast.map { "\($0)d" } ?? "—", "Since last")])
            Text("One missed day a week doesn't end your streak.").font(.caption).foregroundStyle(Theme.dim)
            bars("Workouts per week", s.workouts.byWeek.map { (String($0.weekStart.suffix(5)), Double($0.count)) })
        }
        section("Strength") {
            tiles([(String(s.strength.totalSets), "Sets"), (String(s.strength.prs), "PRs")])
            bars("Volume per week (kg)", s.strength.volumeByWeek.map { (String($0.weekStart.suffix(5)), $0.volume) })
            if !s.strength.recentPRs.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(text: "Recent PRs")
                    ForEach(Array(s.strength.recentPRs.enumerated()), id: \.offset) { _, p in
                        HStack { Label { Text(p.exercise) } icon: { Image(systemName: "trophy.fill").foregroundStyle(Theme.accent) }.font(.subheadline); Spacer()
                            Text("\(p.reps) × \(InputRules.format(p.weight))\(p.unit)").font(.caption.monospacedDigit()).foregroundStyle(Theme.dim) }
                    }
                }.card()
            }
            if !s.strength.exercises.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(text: "Exercises")
                    ForEach(s.strength.exercises) { e in
                        HStack { Text(e.name).font(.subheadline); Spacer()
                            Text("\(InputRules.format(e.currentWeight)) kg × \(e.currentReps) · max \(InputRules.format(e.maxWeight))").font(.caption.monospacedDigit()).foregroundStyle(Theme.dim) }
                    }
                }.card()
            }
        }
        section("Consistency") {
            tiles([(String(s.consistency.total), "Ticks"), (String(format: "%.1f", s.consistency.avgPerDay), "Per day"), (String(s.consistency.activeDays), "Active days")])
            bars("Ticks by weekday", s.consistency.byWeekday.map { (["M", "T", "W", "T", "F", "S", "S"][min($0.dow, 6)], Double($0.count)) })
        }
        section("Hydration") {
            tiles([(String(format: "%.1f", s.water.avgCount), "Avg cups"), ("\(s.water.daysHitTarget)/\(s.water.daysLogged)", "On target"), ("\(s.water.bestStreak)d", "Best streak")])
        }
        section("Weight") {
            if let latest = s.weight.latest {
                tiles([(InputRules.format(latest.weight), "Latest kg"), (s.weight.start.map { InputRules.format($0.weight) } ?? "—", "Start kg"),
                       (s.weight.change.map { ($0 > 0 ? "+" : "") + InputRules.format($0) } ?? "—", "Change kg")])
                if s.weight.series.count >= 2 { Sparkline(values: s.weight.series.map(\.weight)).frame(height: 110).card() }
            } else { Text("No weigh-ins yet.").foregroundStyle(Theme.dim) }
        }
    }

    func section<C: View>(_ title: String, @ViewBuilder _ body: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) { Text(title).font(.system(.title2, design: .rounded, weight: .bold)).accessibilityAddTraits(.isHeader); body() }.frame(maxWidth: .infinity, alignment: .leading)
    }

    func tiles(_ items: [(String, String)]) -> some View {
        HStack(spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, t in
                VStack(spacing: 4) {
                    Text(t.0).font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    Text(t.1).font(.caption).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line, lineWidth: 1))
            }
        }
    }

    func bars(_ title: String, _ points: [(String, Double)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: title)
            BarChart(points: points).frame(height: 130)
        }.card()
    }
}

struct BarChart: View {
    let points: [(String, Double)]
    var body: some View {
        let maxV = max(points.map(\.1).max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                VStack(spacing: 4) {
                    GeometryReader { geo in
                        VStack { Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(p.1 > 0 ? Theme.accent : Theme.line)
                                .frame(height: max(3, geo.size.height * p.1 / maxV))
                        }
                    }
                    Text(p.0).font(.caption2.monospacedDigit()).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.5)
                }
            }
        }
    }
}

struct Sparkline: View {
    let values: [Double]
    var body: some View {
        GeometryReader { geo in
            let lo = values.min() ?? 0, hi = values.max() ?? 1
            let span = max(hi - lo, 0.1)
            Path { p in
                for (i, v) in values.enumerated() {
                    let x = geo.size.width * CGFloat(i) / CGFloat(max(values.count - 1, 1))
                    let y = geo.size.height - CGFloat((v - lo) / span) * (geo.size.height - 8) - 4
                    i == 0 ? p.move(to: CGPoint(x: x, y: y)) : p.addLine(to: CGPoint(x: x, y: y))
                }
            }.stroke(Theme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
    }
}
