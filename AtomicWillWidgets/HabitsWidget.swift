//
//  HabitsWidget.swift
//  AtomicWillWidgets
//

import AppIntents
import SwiftUI
import WidgetKit

/// Log habits and check off tasks right from the Home Screen or desktop.
struct HabitsWidget: Widget {
    let kind = "HabitsWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: HabitsWidgetConfiguration.self, provider: HabitsProvider()) { entry in
            HabitsWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Habits")
        .description("Log today's habits and check off tasks without opening the app.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct HabitsWidgetConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Habits"
    static let description = IntentDescription("Choose which habits to show. Leave empty to show everything scheduled today.")

    @Parameter(title: "Habits")
    var habits: [HabitEntity]?
}

nonisolated struct HabitsProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> HabitsEntry {
        .sample
    }

    func snapshot(for configuration: HabitsWidgetConfiguration, in context: Context) async -> HabitsEntry {
        let entry = await WidgetData.habitsEntry(selection: configuration.habits)
        // The widget gallery looks better with sample habits than an empty list.
        return context.isPreview && entry.items.isEmpty ? .sample : entry
    }

    func timeline(for configuration: HabitsWidgetConfiguration, in context: Context) async -> Timeline<HabitsEntry> {
        let entry = await WidgetData.habitsEntry(selection: configuration.habits)
        return Timeline(entries: [entry], policy: .after(WidgetData.nextMidnight(after: entry.date)))
    }
}

struct HabitsWidgetView: View {
    let entry: HabitsEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if entry.items.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.title2)
                    .foregroundStyle(Color.dayRing)
                Text("Nothing scheduled today")
                    .font(.footnote.weight(.medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
        } else {
            switch family {
            case .systemMedium: MediumHabits(items: Array(entry.items.prefix(4)))
            case .systemLarge: LargeHabits(entry: entry)
            default: SmallHabit(item: entry.items[0])
            }
        }
    }
}

// MARK: - Small

/// One habit, with a big button to log it.
private struct SmallHabit: View {
    let item: HabitItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                WidgetHabitIcon(item: item, size: 28)
                Spacer()
                if item.kind == .repeating {
                    Text(item.count, format: .number)
                        .font(.title.weight(.bold).monospacedDigit())
                        .contentTransition(.numericText(value: Double(item.count)))
                }
            }
            Spacer(minLength: 0)
            Text(item.entity.name)
                .font(.headline)
                .lineLimit(2)
            HStack(alignment: .bottom) {
                Text(item.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                LogButton(item: item, size: 40)
            }
        }
    }
}

// MARK: - Medium

/// Up to four habits in a two-by-two grid.
private struct MediumHabits: View {
    let items: [HabitItem]

    var body: some View {
        Grid(horizontalSpacing: 12, verticalSpacing: 10) {
            ForEach(Array(stride(from: 0, to: items.count, by: 2)), id: \.self) { start in
                GridRow {
                    HabitTile(item: items[start])
                    if start + 1 < items.count {
                        HabitTile(item: items[start + 1])
                    } else {
                        Color.clear
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: items.count > 2 ? .center : .top)
    }
}

private struct HabitTile: View {
    let item: HabitItem

    var body: some View {
        HStack(spacing: 8) {
            WidgetHabitIcon(item: item, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.entity.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(item.detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            LogButton(item: item, size: 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Large

/// Today's ring and a list of habits, with undo for anything logged today.
private struct LargeHabits: View {
    let entry: HabitsEntry
    private let maxRows = 6

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                DayRingView(summary: entry.summary, thickness: 0.16)
                    .frame(width: 34, height: 34)
                    .widgetAccentable()
                VStack(alignment: .leading, spacing: 0) {
                    Text("Today")
                        .font(.headline)
                    Text(entry.date, format: .dateTime.weekday(.wide).month().day())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let progress = entry.summary.progress {
                    Text(progress, format: .percent.precision(.fractionLength(0)))
                        .font(.title3.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color.dayRing)
                }
            }

            VStack(spacing: 6) {
                ForEach(entry.items.prefix(maxRows)) { item in
                    HabitRow(item: item)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)

            if entry.items.count > maxRows {
                Text("+\(entry.items.count - maxRows) more")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct HabitRow: View {
    let item: HabitItem

    var body: some View {
        HStack(spacing: 10) {
            WidgetHabitIcon(item: item, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.entity.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .strikethrough(item.isTaskDone)
                Text(item.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if item.kind == .repeating, item.canUndo {
                Button(intent: UndoHabitIntent(habit: item.entity)) {
                    Image(systemName: "minus")
                        .font(.caption.weight(.bold))
                        .frame(width: 26, height: 26)
                        .background(.fill.tertiary, in: .circle)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Remove a completion of \(item.entity.name)")
            }
            LogButton(item: item, size: 32)
        }
    }
}

// MARK: - Shared pieces

struct WidgetHabitIcon: View {
    let item: HabitItem
    let size: CGFloat

    var body: some View {
        Image(systemName: item.entity.symbolName)
            .font(.system(size: size * 0.5))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(item.color.gradient, in: .rect(cornerRadius: size * 0.25))
            .widgetAccentable()
            .accessibilityHidden(true)
    }
}

/// `+` with the period's progress ring around it for habits; a checkbox for one-time tasks.
struct LogButton: View {
    let item: HabitItem
    let size: CGFloat

    var body: some View {
        switch item.kind {
        case .repeating:
            Button(intent: LogHabitIntent(habit: item.entity)) {
                ZStack {
                    ProgressRing(progress: min(item.completion, 2), color: item.color, lineWidth: size * 0.1)
                    Image(systemName: "plus")
                        .font(.system(size: size * 0.4, weight: .bold))
                        .foregroundStyle(item.color)
                }
                .frame(width: size, height: size)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Log \(item.entity.name)")

        case .oneTime:
            if item.isTaskDone {
                Button(intent: UndoHabitIntent(habit: item.entity)) {
                    taskSymbol("checkmark.circle.fill")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mark \(item.entity.name) as open")
            } else {
                Button(intent: LogHabitIntent(habit: item.entity)) {
                    taskSymbol("circle")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Complete \(item.entity.name)")
            }
        }
    }

    private func taskSymbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: size * 0.85))
            .foregroundStyle(item.color)
            .frame(width: size, height: size)
            .contentTransition(.symbolEffect(.replace))
    }
}

#Preview("Small", as: .systemSmall) {
    HabitsWidget()
} timeline: {
    HabitsEntry.sample
}

#Preview("Medium", as: .systemMedium) {
    HabitsWidget()
} timeline: {
    HabitsEntry.sample
}

#Preview("Large", as: .systemLarge) {
    HabitsWidget()
} timeline: {
    HabitsEntry.sample
}
