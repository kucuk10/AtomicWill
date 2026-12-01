//
//  WidgetData.swift
//  AtomicWillWidgets
//

import Foundation
import SwiftData
import SwiftUI
import WidgetKit

// MARK: - Rings

/// One day's ring in the rings widget.
nonisolated struct RingDay: Identifiable {
    let date: Date
    let summary: DaySummary
    let isToday: Bool
    let isFuture: Bool

    var id: Date { date }
}

nonisolated struct RingsEntry: TimelineEntry {
    let date: Date
    let today: RingDay
    /// The 7 days of the current week, in the locale's order.
    let week: [RingDay]
    /// Every day of the current month.
    let month: [RingDay]
    /// Open tasks and unmet daily habits left today, for the Lock Screen.
    let remaining: Int
}

// MARK: - Habits

/// A habit's state today, already worked out for the widgets.
nonisolated struct HabitItem: Identifiable {
    let entity: HabitEntity
    let kind: HabitKind
    let period: HabitPeriod
    let count: Int
    let target: Int
    /// How far the period's goal is completed, for the habit's own ring.
    let completion: Double
    let status: HabitProgress.Status
    let isOnPace: Bool
    let extraCount: Int
    let isTaskDone: Bool
    let canUndo: Bool

    var id: UUID { entity.id }

    var color: Color {
        if status == .overLimit { return .red }
        return (HabitColor(rawValue: entity.colorName) ?? .blue).color
    }

    var detail: LocalizedStringResource {
        switch kind {
        case .oneTime: isTaskDone ? "Done" : "Task"
        case .repeating: "\(count) of \(target) \(period.perTitle)"
        }
    }

    /// A short status line, like the badges in the app's rows.
    var statusText: LocalizedStringResource? {
        switch status {
        case .met: kind == .oneTime ? "Done" : "Goal met"
        case .extra: "+\(extraCount) extra"
        case .overLimit: "Over limit"
        case .inProgress where isOnPace && period != .day: "On pace"
        case .inProgress: nil
        }
    }
}

nonisolated struct HabitsEntry: TimelineEntry {
    let date: Date
    let summary: DaySummary
    let items: [HabitItem]
}

// MARK: - Streak

nonisolated struct StreakEntry: TimelineEntry {
    let date: Date
    /// Days in a row with the ring closed. Today only counts once it's closed, and doesn't break the streak before then.
    let current: Int
    let best: Int
    let isTodayClosed: Bool
    /// The last 14 days, oldest first.
    let recent: [RingDay]
}

// MARK: - Single habit

/// One goal period in a habit's history.
nonisolated struct PeriodResult: Identifiable {
    let start: Date
    let completion: Double
    let status: HabitProgress.Status
    let isCurrent: Bool

    var id: Date { start }
}

nonisolated struct HabitProgressEntry: TimelineEntry {
    let date: Date
    /// `nil` when no habit is chosen yet, or it was deleted.
    let item: HabitItem?
    /// Oldest first, ending with the current period.
    let history: [PeriodResult]
}

// MARK: - Next up

nonisolated struct TaskItem: Identifiable {
    let entity: HabitEntity
    let scheduledDate: Date
    /// Scheduled for an earlier day and still open.
    let isCarriedOver: Bool
    /// Scheduled for a later day, so it can't be completed yet.
    let isUpcoming: Bool

    var id: UUID { entity.id }

    var color: Color { (HabitColor(rawValue: entity.colorName) ?? .blue).color }
}

nonisolated struct NextUpEntry: TimelineEntry {
    let date: Date
    /// Open tasks for today, oldest carried-over ones first, then upcoming ones by date.
    let tasks: [TaskItem]

    var openTodayCount: Int { tasks.filter { !$0.isUpcoming }.count }
}

// MARK: - Building entries

@MainActor
enum WidgetData {
    static func ringsEntry(now: Date = .now) -> RingsEntry {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let habits = (try? HabitStore.allHabits()) ?? []

        let weekStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let week = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
            .map { ring(for: $0, habits: habits, today: today, calendar: calendar) }
        let month = calendar.days(inMonthOf: today)
            .map { ring(for: $0, habits: habits, today: today, calendar: calendar) }

        let remaining = habits.filter { habit in
            guard habit.isScheduled(on: today, today: today, calendar: calendar) else { return false }
            switch habit.kind {
            case .oneTime:
                return habit.oneTimeState(on: today, today: today, calendar: calendar) == .pending
            case .repeating:
                return habit.period == .day && habit.progress(on: today, today: today, calendar: calendar).status == .inProgress
            }
        }.count

        return RingsEntry(
            date: now,
            today: ring(for: today, habits: habits, today: today, calendar: calendar),
            week: week,
            month: month,
            remaining: remaining
        )
    }

    /// Today's habits, or the chosen ones, in the same order as the app's Today list.
    static func habitsEntry(selection: [HabitEntity]?, now: Date = .now) -> HabitsEntry {
        let calendar = Calendar.current
        let all = (try? HabitStore.allHabits()) ?? []
        let summary = DaySummary.make(for: now, habits: all, today: now, calendar: calendar)

        let habits: [Habit]
        if let selection, !selection.isEmpty {
            let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            habits = selection.compactMap { byID[$0.id] }
                .filter { $0.isScheduled(on: now, today: now, calendar: calendar) }
        } else {
            let scheduled = all.filter { $0.isScheduled(on: now, today: now, calendar: calendar) }
            habits = scheduled.sorted { listRank($0) < listRank($1) }
        }

        let items = habits.map { item(for: $0, now: now, calendar: calendar) }
        return HabitsEntry(date: now, summary: summary, items: items)
    }

    static func streakEntry(now: Date = .now) -> StreakEntry {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let habits = (try? HabitStore.allHabits()) ?? []

        // Look back at most a year, or to the first habit, so the widget stays quick.
        let yearAgo = calendar.date(byAdding: .day, value: -364, to: today) ?? today
        let firstStart = habits.map { calendar.startOfDay(for: $0.startDate) }.min() ?? today
        var day = max(yearAgo, firstStart)

        var run = 0
        var best = 0
        var recent: [RingDay] = []
        let recentStart = calendar.date(byAdding: .day, value: -13, to: today) ?? today

        while day <= today {
            let ringDay = ring(for: day, habits: habits, today: today, calendar: calendar)
            if day >= recentStart { recent.append(ringDay) }

            let summary = ringDay.summary
            if summary.isEmpty {
                // Days with nothing scheduled neither extend nor break a streak.
            } else if summary.isComplete {
                run += 1
                best = max(best, run)
            } else if day < today {
                run = 0
            }

            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }

        return StreakEntry(
            date: now,
            current: run,
            best: best,
            isTodayClosed: recent.last?.summary.isComplete ?? false,
            recent: recent
        )
    }

    static func habitProgressEntry(for entity: HabitEntity?, now: Date = .now) -> HabitProgressEntry {
        let calendar = Calendar.current
        guard let entity, let habit = try? HabitStore.habit(withID: entity.id) else {
            return HabitProgressEntry(date: now, item: nil, history: [])
        }

        var history: [PeriodResult] = []
        if habit.kind == .repeating {
            let periodCount = habit.period == .day ? 7 : 6
            for offset in (0..<periodCount).reversed() {
                guard let reference = calendar.date(byAdding: habit.period.calendarComponent, value: -offset, to: now)
                else { continue }
                let interval = habit.periodInterval(containing: reference, calendar: calendar)
                // Past periods are judged on their last day; the current one on today.
                let lastDay = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.start
                let day = offset == 0 ? now : lastDay
                let progress = habit.progress(on: day, today: now, calendar: calendar)
                let started = interval.end > calendar.startOfDay(for: habit.startDate)
                history.append(PeriodResult(
                    start: interval.start,
                    completion: started ? progress.completion : 0,
                    status: started ? progress.status : .inProgress,
                    isCurrent: offset == 0
                ))
            }
        }

        return HabitProgressEntry(date: now, item: item(for: habit, now: now, calendar: calendar), history: history)
    }

    static func nextUpEntry(now: Date = .now) -> NextUpEntry {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let tasks = ((try? HabitStore.activeHabits()) ?? [])
            .filter { $0.kind == .oneTime && $0.taskStatus == .pending }
            .sorted { $0.startDate < $1.startDate }
            .map { habit in
                let start = calendar.startOfDay(for: habit.startDate)
                return TaskItem(
                    entity: HabitEntity(habit),
                    scheduledDate: start,
                    isCarriedOver: start < today,
                    isUpcoming: start > today
                )
            }
        return NextUpEntry(date: now, tasks: tasks)
    }

    // MARK: Helpers

    private static func ring(for day: Date, habits: [Habit], today: Date, calendar: Calendar) -> RingDay {
        let isFuture = day > today
        return RingDay(
            date: day,
            // Future days haven't happened yet, so they show an empty track like the app's calendar.
            summary: isFuture ? DaySummary() : DaySummary.make(for: day, habits: habits, today: today, calendar: calendar),
            isToday: calendar.isDate(day, inSameDayAs: today),
            isFuture: isFuture
        )
    }

    private static func item(for habit: Habit, now: Date, calendar: Calendar) -> HabitItem {
        let progress = habit.progress(on: now, today: now, calendar: calendar)
        let isTaskDone = habit.oneTimeState(on: now, today: now, calendar: calendar) == .completed
        return HabitItem(
            entity: HabitEntity(habit),
            kind: habit.kind,
            period: habit.period,
            count: progress.count,
            target: habit.targetCount,
            completion: progress.completion,
            status: progress.status,
            isOnPace: progress.isOnPace,
            extraCount: progress.extraCount,
            isTaskDone: isTaskDone,
            canUndo: habit.kind == .repeating
                ? habit.completionCount(on: now, calendar: calendar) > 0
                : isTaskDone
        )
    }

    /// Tasks, then daily, weekly, and monthly habits, like the app's Today list. The sort is stable,
    /// so habits keep their list order within each group.
    private static func listRank(_ habit: Habit) -> Int {
        switch (habit.kind, habit.period) {
        case (.oneTime, _): 0
        case (.repeating, .day): 1
        case (.repeating, .week): 2
        case (.repeating, .month): 3
        }
    }

    /// Widgets refresh at midnight, when the day and its rings roll over.
    nonisolated static func nextMidnight(after date: Date) -> Date {
        Calendar.current.endOfDay(for: date)
    }
}

// MARK: - Samples for previews and the widget gallery

nonisolated private func sampleRing(_ day: Date, _ index: Int, today: Date) -> RingDay {
    let values: [Double?] = [1, 0.8, 1.2, 0.45, 1, nil, 0.9, 0.6, 1, 0.3, 1, 1, 1, 0.7]
    let isFuture = day > today
    let value = isFuture ? nil : values[index % values.count]
    return RingDay(
        date: day,
        summary: DaySummary(progress: value, daily: value, goals: value, tasks: nil),
        isToday: day == today,
        isFuture: isFuture
    )
}

nonisolated private func sampleItem(
    _ name: String, _ symbol: String, _ color: HabitColor, kind: HabitKind = .repeating,
    period: HabitPeriod = .day, count: Int, target: Int, done: Bool = false
) -> HabitItem {
    let progress = HabitProgress.evaluate(
        count: count, goalType: .atLeast, target: target, minimum: 0, periodElapsed: period == .day ? 1 : 0.5
    )
    return HabitItem(
        entity: HabitEntity(id: UUID(), name: name, symbolName: symbol, colorName: color.rawValue),
        kind: kind, period: period, count: count, target: target,
        completion: kind == .oneTime ? (done ? 1 : 0) : progress.completion,
        status: kind == .oneTime ? (done ? .met : .inProgress) : progress.status,
        isOnPace: kind == .repeating && progress.isOnPace,
        extraCount: progress.extraCount,
        isTaskDone: done, canUndo: count > 0 || done
    )
}

nonisolated extension RingsEntry {
    static var sample: RingsEntry {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)

        let weekStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let week = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
            .enumerated().map { sampleRing($0.element, $0.offset, today: today) }
        let month = calendar.days(inMonthOf: today).enumerated().map { sampleRing($0.element, $0.offset, today: today) }
        let todayRing = week.first { $0.isToday } ?? sampleRing(today, 1, today: today)
        return RingsEntry(date: .now, today: todayRing, week: week, month: month, remaining: 3)
    }
}

nonisolated extension HabitsEntry {
    static var sample: HabitsEntry {
        HabitsEntry(
            date: .now,
            summary: DaySummary(progress: 0.7, daily: 0.75, goals: 0.8, tasks: 0.5),
            items: [
                sampleItem("Call the bank", "phone.fill", .teal, kind: .oneTime, count: 0, target: 1),
                sampleItem("Drink water", "drop.fill", .blue, count: 5, target: 8),
                sampleItem("Read", "book.fill", .orange, count: 1, target: 1),
                sampleItem("Meditate", "figure.mind.and.body", .purple, count: 0, target: 1),
                sampleItem("Run", "figure.run", .green, period: .week, count: 2, target: 3),
                sampleItem("Gym", "dumbbell.fill", .red, period: .week, count: 1, target: 2),
            ]
        )
    }
}

nonisolated extension StreakEntry {
    static var sample: StreakEntry {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let recent = (0..<14).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
            .enumerated().map { sampleRing($0.element, $0.offset + 4, today: today) }
        return StreakEntry(date: .now, current: 12, best: 21, isTodayClosed: true, recent: recent)
    }
}

nonisolated extension HabitProgressEntry {
    static var sample: HabitProgressEntry {
        let calendar = Calendar.current
        let values: [Double] = [1, 0.67, 1.33, 1, 0.33, 0.67]
        let history = values.enumerated().map { index, value in
            let start = calendar.date(byAdding: .weekOfYear, value: index - values.count + 1, to: .now) ?? .now
            let status: HabitProgress.Status = value > 1 ? .extra : value >= 1 ? .met : .inProgress
            return PeriodResult(start: start, completion: value, status: status, isCurrent: index == values.count - 1)
        }
        return HabitProgressEntry(
            date: .now,
            item: sampleItem("Run", "figure.run", .green, period: .week, count: 2, target: 3),
            history: history
        )
    }
}

nonisolated extension NextUpEntry {
    static var sample: NextUpEntry {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func task(_ name: String, _ symbol: String, _ color: HabitColor, days: Int) -> TaskItem {
            TaskItem(
                entity: HabitEntity(id: UUID(), name: name, symbolName: symbol, colorName: color.rawValue),
                scheduledDate: calendar.date(byAdding: .day, value: days, to: today) ?? today,
                isCarriedOver: days < 0,
                isUpcoming: days > 0
            )
        }
        return NextUpEntry(date: .now, tasks: [
            task("Renew passport", "doc.text.fill", .indigo, days: -2),
            task("Call the bank", "phone.fill", .teal, days: 0),
            task("Buy groceries", "cart.fill", .green, days: 0),
            task("Dentist", "heart.fill", .pink, days: 2),
            task("Pay rent", "dollarsign.circle.fill", .orange, days: 4),
        ])
    }
}
