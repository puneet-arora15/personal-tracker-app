import SwiftUI
import TrackerCore
import WidgetKit

/// The Lock Screen widget: the block running now and the one after it.
struct NowNextWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetStore.kind, provider: NowNextProvider()) { entry in
            NowNextView(moment: entry.moment)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Now and next")
        .description("What's on now in your schedule, and what follows.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline])
    }
}

struct NowNextEntry: TimelineEntry {
    let moment: WidgetMoment
    var date: Date { moment.date }
}

/// Every change over the next days is planned at once, so the widget moves on by itself with the app closed.
struct NowNextProvider: TimelineProvider {
    func placeholder(in context: Context) -> NowNextEntry { sample }

    func getSnapshot(in context: Context, completion: @escaping (NowNextEntry) -> Void) {
        let real = WidgetStore.shared?.read()?.moments(from: Date()).first
        completion(real.flatMap { $0.isMissing ? nil : NowNextEntry(moment: $0) } ?? sample)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NowNextEntry>) -> Void) {
        let store = WidgetStore.shared
        let schedule = store?.read()
        if schedule != nil { store?.markDrawn() }
        let moments = (schedule ?? WidgetSchedule(days: [])).moments(from: Date())
        // The app reloads the widget whenever the schedule changes; nothing new can appear without it.
        completion(Timeline(entries: moments.map { NowNextEntry(moment: $0) }, policy: .never))
    }

    private var sample: NowNextEntry {
        let now = Date()
        return NowNextEntry(moment: WidgetMoment(date: now,
                                                 now: .init(title: "💼 Work", start: now, end: now.addingTimeInterval(3600)),
                                                 next: .init(title: "🍽 Lunch", start: now.addingTimeInterval(3600), end: now.addingTimeInterval(7200))))
    }
}

struct NowNextView: View {
    @Environment(\.widgetFamily) private var family
    let moment: WidgetMoment

    var body: some View {
        if family == .accessoryInline {
            Text(inline)
        } else {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline).widgetAccentable()
                Text(detail).font(.caption)
                if let next = moment.next, moment.now != nil {
                    Text("Next: \(next.title)").font(.caption).foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var title: String {
        if moment.isMissing { return "Tracker" }
        return moment.now?.title ?? "Free time"
    }

    private var detail: String {
        if moment.isMissing { return "Open the app to update" }
        if let now = moment.now { return "until \(time(now.end))" }
        if let next = moment.next { return "\(time(next.start)) \(next.title)" }
        return "Nothing else planned"
    }

    /// One line beside the date, so only the current block, or what ends the free time.
    private var inline: String {
        if moment.isMissing { return "Open Tracker" }
        if let now = moment.now { return "\(now.title) until \(time(now.end))" }
        if let next = moment.next { return "\(time(next.start)) \(next.title)" }
        return "Free time"
    }

    private func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
}
