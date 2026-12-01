//
//  HabitIntents.swift
//  AtomicWill
//

import AppIntents
import Foundation
import SwiftData
import WidgetKit

/// Logs a completion for a repeating habit, or completes a one-time task, for today.
///
/// Used by Shortcuts and Siri, and by the buttons in the habits widget.
struct LogHabitIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Habit"
    static let description = IntentDescription("Logs a completion for a habit, or completes a one-time task, for today.")

    @Parameter(title: "Habit")
    var habit: HabitEntity

    init() {}

    init(habit: HabitEntity) {
        self.habit = habit
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$habit)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let calendar = Calendar.current
        let today = Date.now
        let model = try HabitStore.scheduledHabit(withID: habit.id, today: today, calendar: calendar)

        switch model.kind {
        case .repeating:
            model.logCompletion(on: today, calendar: calendar, in: HabitStore.context)
        case .oneTime:
            model.resolveTask(as: .completed, on: today, calendar: calendar)
        }
        try HabitStore.saveAndReloadWidgets()

        return .result(dialog: IntentDialog(stringLiteral: model.progressSentence(today: today, calendar: calendar)))
    }
}

/// Removes today's most recent completion of a repeating habit, or reopens a one-time task.
struct UndoHabitIntent: AppIntent {
    static let title: LocalizedStringResource = "Undo Habit Log"
    static let description = IntentDescription("Removes today's latest completion of a habit, or reopens a one-time task.")

    @Parameter(title: "Habit")
    var habit: HabitEntity

    init() {}

    init(habit: HabitEntity) {
        self.habit = habit
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Undo the last log of \(\.$habit)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let calendar = Calendar.current
        let today = Date.now
        let model = try HabitStore.scheduledHabit(withID: habit.id, today: today, calendar: calendar)

        switch model.kind {
        case .repeating:
            guard model.completionCount(on: today, calendar: calendar) > 0 else {
                throw HabitIntentError.nothingToUndo(habit.name)
            }
            model.removeCompletion(on: today, calendar: calendar, in: HabitStore.context)
        case .oneTime:
            guard model.taskStatus != .pending else { throw HabitIntentError.nothingToUndo(habit.name) }
            model.resolveTask(as: .pending, on: today, calendar: calendar)
        }
        try HabitStore.saveAndReloadWidgets()

        return .result(dialog: IntentDialog(stringLiteral: model.progressSentence(today: today, calendar: calendar)))
    }
}

/// Reports how far today's ring is closed.
struct GetTodayProgressIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Today's Progress"
    static let description = IntentDescription("Returns how much of today's ring is closed, from 0 to 1. Above 1 means extras.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Double> & ProvidesDialog {
        let calendar = Calendar.current
        let today = Date.now
        let summary = DaySummary.make(for: today, habits: try HabitStore.allHabits(), today: today, calendar: calendar)

        guard let progress = summary.progress else {
            return .result(value: 0, dialog: "Nothing is scheduled today.")
        }
        let percent = progress.formatted(.percent.precision(.fractionLength(0)))
        let dialog: IntentDialog = summary.isComplete
            ? "Your ring is closed at \(percent). Nice work!"
            : "Your ring is at \(percent) today."
        return .result(value: progress, dialog: dialog)
    }
}

// MARK: - Support

nonisolated enum HabitIntentError: Error, CustomLocalizedStringResourceConvertible {
    case notFound
    case notScheduledToday(String)
    case nothingToUndo(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notFound: "That habit no longer exists."
        case .notScheduledToday(let name): "\(name) isn't scheduled for today."
        case .nothingToUndo(let name): "There's nothing to undo for \(name) today."
        }
    }
}

extension HabitStore {
    /// The habit with `id`, as long as it's on today's list.
    static func scheduledHabit(withID id: UUID, today: Date, calendar: Calendar) throws -> Habit {
        guard let habit = try habit(withID: id) else { throw HabitIntentError.notFound }
        guard habit.isScheduled(on: today, today: today, calendar: calendar) else {
            throw HabitIntentError.notScheduledToday(habit.name)
        }
        return habit
    }

    static func saveAndReloadWidgets() throws {
        try context.save()
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
    }
}

extension Habit {
    /// A short spoken summary of the habit's state today, such as "Run: 2 of 3 per week."
    func progressSentence(today: Date, calendar: Calendar) -> String {
        switch kind {
        case .oneTime:
            let done = oneTimeState(on: today, today: today, calendar: calendar) == .completed
            return done ? String(localized: "\(name) is done.") : String(localized: "\(name) is open again.")
        case .repeating:
            let progress = progress(on: today, today: today, calendar: calendar)
            let per = String(localized: period.perTitle)
            switch progress.status {
            case .overLimit:
                return String(localized: "\(name): \(progress.count) \(per), over the limit of \(targetCount).")
            case .extra:
                return String(localized: "\(name): \(progress.count) of \(targetCount) \(per), \(progress.extraCount) extra.")
            case .met, .inProgress:
                return String(localized: "\(name): \(progress.count) of \(targetCount) \(per).")
            }
        }
    }
}
