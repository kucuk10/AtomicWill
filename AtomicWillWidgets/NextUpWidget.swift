//
//  NextUpWidget.swift
//  AtomicWillWidgets
//

import AppIntents
import SwiftUI
import WidgetKit

/// Open one-time tasks, carried-over ones first, followed by what's coming up.
struct NextUpWidget: Widget {
    let kind = "NextUpWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: NextUpProvider()) { entry in
            NextUpWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Next Up")
        .description("Check off open tasks, including ones carried over from earlier days.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

nonisolated struct NextUpProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextUpEntry {
        .sample
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (NextUpEntry) -> Void) {
        let isPreview = context.isPreview
        Task { @MainActor in
            let entry = WidgetData.nextUpEntry()
            completion(isPreview && entry.tasks.isEmpty ? .sample : entry)
        }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<NextUpEntry>) -> Void) {
        Task { @MainActor in
            let entry = WidgetData.nextUpEntry()
            completion(Timeline(entries: [entry], policy: .after(WidgetData.nextMidnight(after: entry.date))))
        }
    }
}

struct NextUpWidgetView: View {
    let entry: NextUpEntry
    @Environment(\.widgetFamily) private var family

    private var maxRows: Int {
        switch family {
        case .systemLarge: 7
        case .systemMedium: 3
        default: 1
        }
    }

    var body: some View {
        if entry.tasks.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
                Text("No open tasks")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        } else if family == .systemSmall {
            SmallTask(task: entry.tasks[0], openToday: entry.openTodayCount)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Next Up")
                        .font(.headline)
                    Spacer()
                    if entry.openTodayCount > 0 {
                        Text("\(entry.openTodayCount) open")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                VStack(spacing: family == .systemLarge ? 8 : 6) {
                    ForEach(entry.tasks.prefix(maxRows)) { task in
                        TaskRow(task: task)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }
}

private struct SmallTask: View {
    let task: TaskItem
    let openToday: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                Text("Next Up")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.dayRing)
                    .textCase(.uppercase)
                Spacer()
                if openToday > 1 {
                    Text("+\(openToday - 1)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            Text(task.entity.name)
                .font(.headline)
                .lineLimit(3)
            HStack(alignment: .bottom) {
                TaskDateLabel(task: task)
                    .font(.caption)
                Spacer(minLength: 4)
                TaskCheckbox(task: task, size: 36)
            }
        }
    }
}

private struct TaskRow: View {
    let task: TaskItem

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: task.entity.symbolName)
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(task.color.gradient, in: .rect(cornerRadius: 6.5))
                .widgetAccentable()
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(task.entity.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                TaskDateLabel(task: task)
                    .font(.caption2)
            }
            Spacer(minLength: 4)
            TaskCheckbox(task: task, size: 28)
        }
        .opacity(task.isUpcoming ? 0.6 : 1)
    }
}

private struct TaskDateLabel: View {
    let task: TaskItem

    var body: some View {
        if task.isCarriedOver {
            Label {
                Text("From \(task.scheduledDate, format: .dateTime.month(.abbreviated).day())")
            } icon: {
                Image(systemName: "arrow.turn.down.right")
            }
            .foregroundStyle(.orange)
            .lineLimit(1)
        } else if task.isUpcoming {
            Text(task.scheduledDate, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                .foregroundStyle(.secondary)
                .lineLimit(1)
        } else {
            Text("Today")
                .foregroundStyle(.secondary)
        }
    }
}

/// Completes the task. Upcoming tasks can't be completed yet, so they show an empty circle without a button.
private struct TaskCheckbox: View {
    let task: TaskItem
    let size: CGFloat

    var body: some View {
        if task.isUpcoming {
            symbol
        } else {
            Button(intent: LogHabitIntent(habit: task.entity)) { symbol }
                .buttonStyle(.plain)
                .accessibilityLabel("Complete \(task.entity.name)")
        }
    }

    private var symbol: some View {
        Image(systemName: "circle")
            .font(.system(size: size * 0.85))
            .foregroundStyle(task.isUpcoming ? AnyShapeStyle(.tertiary) : AnyShapeStyle(task.color))
            .frame(width: size, height: size)
    }
}

#Preview("Small", as: .systemSmall) {
    NextUpWidget()
} timeline: {
    NextUpEntry.sample
}

#Preview("Medium", as: .systemMedium) {
    NextUpWidget()
} timeline: {
    NextUpEntry.sample
}

#Preview("Large", as: .systemLarge) {
    NextUpWidget()
} timeline: {
    NextUpEntry.sample
}
