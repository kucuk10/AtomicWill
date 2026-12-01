//
//  LogHabitControl.swift
//  AtomicWillWidgets
//

import AppIntents
import SwiftUI
import WidgetKit

/// Logs a chosen habit with one press, from Control Center, the Lock Screen, or the Action button.
struct LogHabitControl: ControlWidget {
    static let kind = "LogHabitControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: Self.kind, provider: LogHabitControlProvider()) { value in
            ControlWidgetButton(action: value.action) {
                Label {
                    Text(value.title)
                    Text(value.detail)
                } icon: {
                    Image(systemName: value.symbolName)
                }
            }
            .tint(value.tint)
        }
        .displayName("Log Habit")
        .description("Log a habit with one press.")
        .promptsForUserConfiguration()
    }
}

struct LogHabitControlConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Log Habit"

    @Parameter(title: "Habit")
    var habit: HabitEntity?
}

/// What the control shows: the habit and today's progress.
nonisolated struct LogHabitControlValue {
    let habit: HabitEntity?
    let detail: String

    var title: String { habit?.name ?? String(localized: "Log Habit") }
    var symbolName: String { habit?.symbolName ?? "plus.circle" }
    var tint: Color { habit.flatMap { HabitColor(rawValue: $0.colorName)?.color } ?? .dayRing }

    var action: LogHabitIntent {
        // `promptsForUserConfiguration` makes people pick a habit before the control is added.
        habit.map { LogHabitIntent(habit: $0) } ?? LogHabitIntent()
    }
}

nonisolated struct LogHabitControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration: LogHabitControlConfiguration) -> LogHabitControlValue {
        LogHabitControlValue(habit: configuration.habit, detail: String(localized: "Tap to log"))
    }

    func currentValue(configuration: LogHabitControlConfiguration) async throws -> LogHabitControlValue {
        await LogHabitControlValue.current(for: configuration.habit)
    }
}

extension LogHabitControlValue {
    @MainActor
    static func current(for entity: HabitEntity?) -> LogHabitControlValue {
        guard let entity, let habit = try? HabitStore.habit(withID: entity.id) else {
            return LogHabitControlValue(habit: entity, detail: String(localized: "Choose a habit"))
        }
        let calendar = Calendar.current
        let now = Date.now
        let detail: String
        switch habit.kind {
        case .oneTime:
            let done = habit.oneTimeState(on: now, today: now, calendar: calendar) == .completed
            detail = done ? String(localized: "Done") : String(localized: "Open")
        case .repeating:
            let progress = habit.progress(on: now, today: now, calendar: calendar)
            detail = String(localized: "\(progress.count) of \(habit.targetCount) \(String(localized: habit.period.perTitle))")
        }
        return LogHabitControlValue(habit: HabitEntity(habit), detail: detail)
    }
}
