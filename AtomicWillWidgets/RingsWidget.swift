//
//  RingsWidget.swift
//  AtomicWillWidgets
//

import SwiftUI
import WidgetKit

/// Completion rings: today on small, this week on medium, and this month on large.
struct RingsWidget: Widget {
    let kind = "RingsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: RingsProvider()) { entry in
            RingsWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Rings")
        .description("See today's ring, your week, or your whole month.")
        .supportedFamilies(Self.families)
    }

    private static var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        #else
        [.systemSmall, .systemMedium, .systemLarge]
        #endif
    }
}

nonisolated struct RingsProvider: TimelineProvider {
    func placeholder(in context: Context) -> RingsEntry {
        .sample
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (RingsEntry) -> Void) {
        Task { @MainActor in
            completion(WidgetData.ringsEntry())
        }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<RingsEntry>) -> Void) {
        Task { @MainActor in
            let entry = WidgetData.ringsEntry()
            completion(Timeline(entries: [entry], policy: .after(WidgetData.nextMidnight(after: entry.date))))
        }
    }
}

struct RingsWidgetView: View {
    let entry: RingsEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .systemMedium: WeekRings(entry: entry)
        case .systemLarge: MonthRings(entry: entry)
        #if os(iOS)
        case .accessoryCircular: CircularRing(entry: entry)
        case .accessoryRectangular: RectangularRing(entry: entry)
        case .accessoryInline: InlineRing(entry: entry)
        #endif
        default: TodayRing(day: entry.today)
        }
    }
}

// MARK: - Lock Screen

#if os(iOS)
private struct CircularRing: View {
    let entry: RingsEntry

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            DayRingView(summary: entry.today.summary, thickness: 0.13) {
                PercentLabel(summary: entry.today.summary, showsSymbol: false)
                    .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                    .minimumScaleFactor(0.6)
            }
            .padding(2)
            .widgetAccentable()
        }
    }
}

private struct RectangularRing: View {
    let entry: RingsEntry

    var body: some View {
        HStack(spacing: 8) {
            DayRingView(summary: entry.today.summary, thickness: 0.16)
                .widgetAccentable()
            VStack(alignment: .leading, spacing: 0) {
                PercentLabel(summary: entry.today.summary)
                    .font(.headline.monospacedDigit())
                    .widgetAccentable()
                RemainingLabel(entry: entry)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct InlineRing: View {
    let entry: RingsEntry

    var body: some View {
        if let progress = entry.today.summary.progress {
            let percent = progress.formatted(.percent.precision(.fractionLength(0)))
            if entry.remaining > 0 {
                Label("\(percent) · \(entry.remaining) left", systemImage: "circle.dashed")
            } else {
                Label("\(percent) · All done", systemImage: "checkmark.circle")
            }
        } else {
            Label("Nothing scheduled", systemImage: "circle.dashed")
        }
    }
}

private struct RemainingLabel: View {
    let entry: RingsEntry

    var body: some View {
        if entry.today.summary.isEmpty {
            Text("Nothing scheduled")
        } else if entry.remaining > 0 {
            Text("^[\(entry.remaining) item](inflect: true) left today")
        } else {
            Text("All done today")
        }
    }
}
#endif

// MARK: - Small

private struct TodayRing: View {
    let day: RingDay

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(day.date, format: .dateTime.weekday(.wide))
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.dayRing)
                .textCase(.uppercase)

            DayRingView(summary: day.summary, thickness: 0.14) {
                PercentLabel(summary: day.summary)
                    .font(.title2.weight(.bold).monospacedDigit())
            }
            .widgetAccentable()
        }
    }
}

// MARK: - Medium

private struct WeekRings: View {
    let entry: RingsEntry
    @Environment(\.calendar) private var calendar

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("This Week")
                    .font(.headline)
                Spacer()
                PercentLabel(summary: entry.today.summary)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 6) {
                ForEach(entry.week) { day in
                    VStack(spacing: 4) {
                        Text(calendar.veryShortStandaloneWeekdaySymbols[calendar.component(.weekday, from: day.date) - 1])
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(day.isToday ? Color.dayRing : .secondary)
                        DayRingCell(day: day, thickness: 0.15)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
        }
    }
}

// MARK: - Large

private struct MonthRings: View {
    let entry: RingsEntry
    @Environment(\.calendar) private var calendar

    /// Leading blanks so the 1st lands under the right weekday.
    private var leadingBlanks: Int {
        guard let first = entry.month.first?.date else { return 0 }
        return (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
    }

    private var closedDays: (closed: Int, tracked: Int) {
        let tracked = entry.month.filter { !$0.isFuture && !$0.summary.isEmpty }
        return (tracked.filter(\.summary.isComplete).count, tracked.count)
    }

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.date, format: .dateTime.month(.wide))
                    .font(.headline)
                Spacer()
                Label("\(closedDays.closed) of \(closedDays.tracked)", systemImage: "trophy.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("\(closedDays.closed) of \(closedDays.tracked) days with the ring closed")
            }

            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(calendar.orderedWeekdays, id: \.self) { weekday in
                    Text(calendar.veryShortStandaloneWeekdaySymbols[weekday - 1])
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                ForEach(0..<leadingBlanks, id: \.self) { _ in
                    Color.clear.frame(height: 1)
                }
                ForEach(entry.month) { day in
                    DayRingCell(day: day, thickness: 0.12)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }
}

// MARK: - Shared pieces

/// A small ring with the day of the month inside.
private struct DayRingCell: View {
    let day: RingDay
    let thickness: CGFloat
    @Environment(\.calendar) private var calendar

    var body: some View {
        DayRingView(summary: day.summary, thickness: thickness) {
            Text(calendar.component(.day, from: day.date), format: .number)
                .font(.caption2.weight(day.isToday ? .bold : .medium).monospacedDigit())
                .foregroundStyle(day.isToday ? Color.dayRing : day.isFuture ? .secondary : .primary)
                .minimumScaleFactor(0.5)
        }
        .widgetAccentable()
        .opacity(day.isFuture ? 0.5 : 1)
    }
}

private struct PercentLabel: View {
    let summary: DaySummary
    /// Drop the % sign where space is tight, like the circular Lock Screen widget.
    var showsSymbol = true

    var body: some View {
        if let progress = summary.progress {
            if showsSymbol {
                Text(progress, format: .percent.precision(.fractionLength(0)))
            } else {
                Text(Int((progress * 100).rounded()), format: .number)
            }
        } else {
            Text("—").foregroundStyle(.secondary)
        }
    }
}

#Preview("Today", as: .systemSmall) {
    RingsWidget()
} timeline: {
    RingsEntry.sample
}

#Preview("Week", as: .systemMedium) {
    RingsWidget()
} timeline: {
    RingsEntry.sample
}

#Preview("Month", as: .systemLarge) {
    RingsWidget()
} timeline: {
    RingsEntry.sample
}

#if os(iOS)
#Preview("Lock Screen", as: .accessoryRectangular) {
    RingsWidget()
} timeline: {
    RingsEntry.sample
}
#endif
