import SwiftUI
import TrackerCore

/// The Apple Health part of Insights.
extension InsightsView {
    @ViewBuilder func healthContent(_ h: HealthStats) -> some View {
        if h.sleep.nights > 0 { sleepSection(h) }
        if h.activity.days > 0 || h.heart.restingHR != nil || h.heart.hrv != nil { bodySection(h) }
        if h.workouts.count > 0 { workoutSection(h.workouts) }
    }

    private func sleepSection(_ h: HealthStats) -> some View {
        let s = h.sleep
        return section("Sleep") {
            tiles([(s.avgAsleepMin.map(HealthStats.duration) ?? "—", "Average"), (s.avgBed ?? "—", "Asleep at"),
                   (s.avgWake ?? "—", "Awake at"), ("\(s.shortNights)/\(s.nights)", "Under 7h")])
            if s.series.count >= 2 { bars("Hours asleep", s.series.suffix(14).map { (String($0.date.suffix(2)), Double($0.asleepMin) / 60) }) }
            VStack(alignment: .leading, spacing: 8) {
                if let bed = s.bedVsPlanMin, let wake = s.wakeVsPlanMin {
                    SectionLabel(text: "Against your schedule")
                    row("Falling asleep", HealthStats.versusPlan(bed))
                    row("Waking up", HealthStats.versusPlan(wake))
                }
                if let deep = s.avgDeepMin, let rem = s.avgRemMin {
                    SectionLabel(text: "Stages")
                    row("Deep", HealthStats.duration(deep))
                    row("REM", HealthStats.duration(rem))
                }
                SectionLabel(text: "After nights under 7h")
                if h.sleepEffect.rows.isEmpty {
                    Text("Needs at least \(h.sleepEffect.minDays) days after short nights and \(h.sleepEffect.minDays) after longer ones.").font(.caption).foregroundStyle(Theme.dim)
                }
                ForEach(h.sleepEffect.rows, id: \.key) { r in
                    row(r.key == "prs" ? "PRs per gym day" : "Ticks per day", "\(InputRules.format(r.short)), otherwise \(InputRules.format(r.rested))")
                }
            }.card()
        }
    }

    private func bodySection(_ h: HealthStats) -> some View {
        section("Activity and heart") {
            tiles([(h.activity.avgSteps.map { $0.formatted() } ?? "—", "Steps a day"), (h.activity.avgActiveKcal.map { $0.formatted() } ?? "—", "Active kcal"),
                   (h.activity.avgExerciseMin.map { "\($0)m" } ?? "—", "Exercise")])
            VStack(alignment: .leading, spacing: 8) {
                if let hr = h.heart.restingHR { row("Resting heart rate", change(hr, h.heart.restingHRBefore, "bpm")) }
                if let hrv = h.heart.hrv { row("Heart rate variability", change(hrv, h.heart.hrvBefore, "ms")) }
            }.card()
        }
    }

    private func workoutSection(_ w: HealthStats.Workouts) -> some View {
        section("Recorded workouts") {
            tiles([(String(w.count), "Workouts"), (w.avgMinutes.map { "\($0)m" } ?? "—", "Average"), ("\(w.gymDaysRecorded)/\(w.gymDays)", "Gym days recorded")])
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(w.recent.enumerated()), id: \.offset) { _, r in
                    row("\(r.date.suffix(5)) \(r.name)", "\(r.minutes)m" + (r.avgHR.map { " · \($0) bpm" } ?? ""))
                }
            }.card()
        }
    }

    private func row(_ name: String, _ value: String) -> some View {
        HStack { Text(name).font(.subheadline); Spacer(); Text(value).font(.caption.monospacedDigit()).foregroundStyle(Theme.dim) }
    }

    /// "58 bpm, was 60 before": the same length of time before the chosen range.
    private func change(_ now: Double, _ before: Double?, _ unit: String) -> String {
        "\(InputRules.format(now)) \(unit)" + (before.map { ", was \(InputRules.format($0)) before" } ?? "")
    }
}
