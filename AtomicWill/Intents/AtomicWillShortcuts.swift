//
//  AtomicWillShortcuts.swift
//  AtomicWill
//

import AppIntents

/// App Shortcuts that work with Siri, Spotlight, and the Action button without any setup.
nonisolated struct AtomicWillShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogHabitIntent(),
            phrases: [
                "Log \(\.$habit) in \(.applicationName)",
                "Log a habit in \(.applicationName)",
            ],
            shortTitle: "Log Habit",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: UndoHabitIntent(),
            phrases: [
                "Undo \(\.$habit) in \(.applicationName)",
            ],
            shortTitle: "Undo Habit Log",
            systemImageName: "arrow.uturn.backward.circle"
        )
        AppShortcut(
            intent: GetTodayProgressIntent(),
            phrases: [
                "How's my day in \(.applicationName)",
                "Show my \(.applicationName) progress",
            ],
            shortTitle: "Today's Progress",
            systemImageName: "circle.dashed"
        )
    }
}
