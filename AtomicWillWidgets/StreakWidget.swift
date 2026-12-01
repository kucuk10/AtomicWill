//
//  StreakWidget.swift
//  AtomicWillWidgets
//

import SwiftUI
import WidgetKit

/// How many days in a row the ring has been closed, and the best run so far.
struct StreakWidget: Widget {
    let kind = "StreakWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StreakProvider()) { entry in
            StreakWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Streak")
        .description("Keep your streak of closed rings going.")
        .supportedFamilies(Self.families)
    }

    private static var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .accessoryCircular]
        #else
        [.systemSmall, .systemMedium]
        #endif
    }
}

nonisolated struct StreakProvider: TimelineProvider {
    func placeholder(in context: Context) -> StreakEntry {
        .sample
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (StreakEntry) -> Void) {
        Task { @MainActor in
            completion(WidgetData.streakEntry())
        }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<StreakEntry>) -> Void) {
        Task { @MainActor in
            let entry = WidgetData.streakEntry()
            completion(Timeline(entries: [entry], policy: .after(WidgetData.nextMidnight(after: entry.date))))
        }
    }
}

struct StreakWidgetView: View {
    let entry: StreakEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .systemMedium: MediumStreak(entry: entry)
        #if os(iOS)
        case .accessoryCircular: CircularStreak(entry: entry)
        #endif
        default: SmallStreak(entry: entry)
        }
    }
}

private struct SmallStreak: View {
    let entry: StreakEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            FlameIcon(isLit: entry.current > 0)
            Spacer(minLength: 0)
            StreakCount(count: entry.current)
            Text("day streak")
                .font(.caption)
                .foregroundStyle(.secondary)
            if entry.current > 0 && !entry.isTodayClosed {
                Text("Close today's ring")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.dayRing)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else {
                Text("Best: \(entry.best)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MediumStreak: View {
    let entry: StreakEntry
    @Environment(\.calendar) private var calendar

    var body: some View {
        HStack(spacing: 16) {
            SmallStreak(entry: entry)
                .frame(width: 110)

            VStack(alignment: .leading, spacing: 6) {
                Text("Last 2 Weeks")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                    ForEach([0, 7], id: \.self) { start in
                        GridRow {
                            ForEach(entry.recent.dropFirst(start).prefix(7)) { day in
                                DayRingView(summary: day.summary, thickness: 0.16) {
                                    Text(calendar.component(.day, from: day.date), format: .number)
                                        .font(.system(size: 9, weight: day.isToday ? .bold : .medium).monospacedDigit())
                                        .foregroundStyle(day.isToday ? Color.dayRing : .primary)
                                }
                                .widgetAccentable()
                            }
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#if os(iOS)
private struct CircularStreak: View {
    let entry: StreakEntry

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: -2) {
                Image(systemName: "flame.fill")
                    .font(.caption)
                    .widgetAccentable()
                Text(entry.current, format: .number)
                    .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                    .minimumScaleFactor(0.6)
            }
        }
        .accessibilityLabel("\(entry.current) day streak")
    }
}
#endif

private struct FlameIcon: View {
    let isLit: Bool

    var body: some View {
        Image(systemName: "flame.fill")
            .font(.title2)
            .foregroundStyle(isLit ? AnyShapeStyle(Color.dayRing.gradient) : AnyShapeStyle(.tertiary))
            .widgetAccentable()
            .accessibilityHidden(true)
    }
}

private struct StreakCount: View {
    let count: Int

    var body: some View {
        Text(count, format: .number)
            .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
            .minimumScaleFactor(0.5)
            .lineLimit(1)
            .contentTransition(.numericText(value: Double(count)))
    }
}

#Preview("Small", as: .systemSmall) {
    StreakWidget()
} timeline: {
    StreakEntry.sample
}

#Preview("Medium", as: .systemMedium) {
    StreakWidget()
} timeline: {
    StreakEntry.sample
}
