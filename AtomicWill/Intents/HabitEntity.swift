//
//  HabitEntity.swift
//  AtomicWill
//

import AppIntents
import Foundation
import SwiftData

/// A habit as Shortcuts, Siri, and widgets see it.
///
/// The `id` is the habit's persisted `UUID`, so saved shortcuts and configured widgets
/// keep pointing at the same habit across launches.
struct HabitEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Habit")
    static let defaultQuery = HabitQuery()

    let id: UUID

    @Property(title: "Name")
    var name: String

    var symbolName: String
    var colorName: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", image: .init(systemName: symbolName))
    }

    init(id: UUID, name: String, symbolName: String, colorName: String) {
        self.id = id
        self.symbolName = symbolName
        self.colorName = colorName
        self.name = name
    }
}

extension HabitEntity {
    init(_ habit: Habit) {
        self.init(id: habit.id, name: habit.name, symbolName: habit.symbolName, colorName: habit.colorName)
    }
}

struct HabitQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [HabitEntity.ID]) async throws -> [HabitEntity] {
        try HabitStore.habits(withIDs: identifiers).map(HabitEntity.init)
    }

    @MainActor
    func entities(matching string: String) async throws -> [HabitEntity] {
        try HabitStore.activeHabits()
            .filter { $0.name.localizedStandardContains(string) }
            .map(HabitEntity.init)
    }

    /// Today's habits first, then everything else that isn't archived.
    @MainActor
    func suggestedEntities() async throws -> [HabitEntity] {
        let habits = try HabitStore.activeHabits()
        let today = Date.now
        let calendar = Calendar.current
        let scheduled = habits.filter { $0.isScheduled(on: today, today: today, calendar: calendar) }
        let rest = habits.filter { !$0.isScheduled(on: today, today: today, calendar: calendar) && $0.kind == .repeating }
        return (scheduled + rest).map(HabitEntity.init)
    }
}

/// Fetches habits from the shared store for intents and widgets.
@MainActor
enum HabitStore {
    static var context: ModelContext { Persistence.shared.mainContext }

    private static let order = [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)]

    static func habits(withIDs ids: [UUID]) throws -> [Habit] {
        let descriptor = FetchDescriptor<Habit>(predicate: #Predicate { ids.contains($0.id) }, sortBy: order)
        return try context.fetch(descriptor)
    }

    static func habit(withID id: UUID) throws -> Habit? {
        try habits(withIDs: [id]).first
    }

    /// Every habit that isn't archived, in the app's list order.
    static func activeHabits() throws -> [Habit] {
        let descriptor = FetchDescriptor<Habit>(predicate: #Predicate { $0.archivedAt == nil }, sortBy: order)
        return try context.fetch(descriptor)
    }

    static func allHabits() throws -> [Habit] {
        try context.fetch(FetchDescriptor<Habit>(sortBy: order))
    }
}
