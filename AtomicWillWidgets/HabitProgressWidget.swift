//
//  HabitProgressWidget.swift
//  AtomicWillWidgets
//

import AppIntents
import SwiftUI
import WidgetKit

/// One habit's goal for the current period, with its recent history on medium.
struct HabitProgressWidget: Widget {
    let kind = "HabitProgressWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: HabitProgressConfiguration.self, provider: HabitProgressProvider()) { entry in
            HabitProgressWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Habit Progress")
        .description("Follow one habit's goal for the day, week, or month.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .promptsForUserConfiguration()
    }
}

struct HabitProgressConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Habit Progress"
    static let description = IntentDescription("Choose the habit to follow.")

    @Parameter(title: "Habit")
    var habit: HabitEntity?
}

nonisolated struct HabitProgressProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> HabitProgressEntry {
        .sample
    }

    func snapshot(for configuration: HabitProgressConfiguration, in context: Context) async -> HabitProgressEntry {
        let entry = await WidgetData.habitProgressEntry(for: configuration.habit)
        return context.isPreview && entry.item == nil ? .sample : entry
    }

    func timeline(for configuration: HabitProgressConfiguration, in context: Context) async -> Timeline<HabitProgressEntry> {
        let entry = await WidgetData.habitProgressEntry(for: configuration.habit)
        return Timeline(entries: [entry], policy: .after(WidgetData.nextMidnight(after: entry.date)))
    }
}

struct HabitProgressWidgetView: View {
    let entry: HabitProgressEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let item = entry.item {
            if family == .systemMedium {
                HStack(spacing: 16) {
                    CurrentPeriod(item: item)
                    History(item: item, history: entry.history)
                }
            } else {
                CurrentPeriod(item: item)
            }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "square.stack.3d.up")
                    .font(.title2)
                    .foregroundStyle(Color.dayRing)
                Text("Edit the widget to choose a habit")
                    .font(.footnote.weight(.medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// The habit's ring for the current period, with a log button.
private struct CurrentPeriod: View {
    let item: HabitItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                WidgetHabitIcon(item: item, size: 22)
                Text(item.entity.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }

            HStack(alignment: .bottom) {
                ZStack {
                    ProgressRing(progress: min(item.completion, 2), color: item.color, lineWidth: 9)
                        .widgetAccentable()
                    VStack(spacing: -2) {
                        Text(item.count, format: .number)
                            .font(.title2.weight(.bold).monospacedDigit())
                            .contentTransition(.numericText(value: Double(item.count)))
                        if item.kind == .repeating {
                            Text("of \(item.target)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: 76, height: 76)
                Spacer(minLength: 0)
                LogButton(item: item, size: 34)
            }

            Group {
                if let status = item.statusText {
                    Text(status)
                        .foregroundStyle(item.status == .overLimit ? .red : item.isOnPace ? .orange : .green)
                } else {
                    Text(item.kind == .repeating ? item.period.title : "One-time task")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.caption.weight(.semibold))
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A bar per recent period, oldest on the left.
private struct History: View {
    let item: HabitItem
    let history: [PeriodResult]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(alignment: .bottom, spacing: 6) {
                ForEach(history) { period in
                    VStack(spacing: 4) {
                        Bar(period: period, color: item.color)
                        Text(label(for: period.start))
                            .font(.system(size: 9, weight: period.isCurrent ? .bold : .medium))
                            .foregroundStyle(period.isCurrent ? .primary : .secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var title: LocalizedStringResource {
        switch item.period {
        case .day: "Last 7 Days"
        case .week: "Last 6 Weeks"
        case .month: "Last 6 Months"
        }
    }

    private func label(for date: Date) -> String {
        switch item.period {
        case .day: date.formatted(.dateTime.weekday(.narrow))
        case .week: date.formatted(.dateTime.month(.abbreviated).day())
        case .month: date.formatted(.dateTime.month(.abbreviated))
        }
    }
}

private struct Bar: View {
    let period: PeriodResult
    let color: Color

    private var fill: Color {
        switch period.status {
        case .overLimit: .red
        case .met, .extra: color
        case .inProgress: color.opacity(0.5)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let fraction = min(max(period.completion, 0), 1)
            ZStack(alignment: .bottom) {
                Capsule().fill(color.opacity(0.15))
                Capsule()
                    .fill(fill.gradient)
                    .frame(height: max(proxy.size.height * fraction, fraction > 0 ? proxy.size.width : 0))
                    .widgetAccentable()
            }
        }
        .frame(maxWidth: 16)
        .overlay(alignment: .top) {
            if period.status == .extra {
                Image(systemName: "plus")
                    .font(.system(size: 7, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.top, 3)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(period.start, format: .dateTime.month().day()))
        .accessibilityValue(Text(period.completion, format: .percent.precision(.fractionLength(0))))
    }
}

#Preview("Small", as: .systemSmall) {
    HabitProgressWidget()
} timeline: {
    HabitProgressEntry.sample
}

#Preview("Medium", as: .systemMedium) {
    HabitProgressWidget()
} timeline: {
    HabitProgressEntry.sample
}
