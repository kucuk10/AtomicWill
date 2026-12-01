//
//  Persistence.swift
//  AtomicWill
//

import Foundation
import SwiftData

enum Persistence {
    /// iCloud sync is turned off until the app has an iCloud container in the developer account.
    ///
    /// To turn it on:
    /// 1. Add the iCloud capability with CloudKit, using `cloudKitContainerIdentifier`.
    /// 2. Add the Background Modes capability with Remote notifications.
    /// 3. Set this flag to `true`.
    ///
    /// The models already meet CloudKit's rules: all attributes have defaults,
    /// relationships are optional, and nothing uses unique constraints.
    static let isCloudSyncEnabled = false
    static let cloudKitContainerIdentifier = "iCloud.ca.dal.kucuk.AtomicWill"

    /// The App Group shared by the app and the widget extension, so both open the same store.
    static let appGroupIdentifier = "group.ca.dal.kucuk.AtomicWill"

    static let schema = Schema([Habit.self, HabitCompletion.self])

    /// The app's store, shared by the UI, widgets, and App Intents so changes from any of them show up everywhere.
    static let shared = makeContainer()

    static func makeContainer(inMemory: Bool = false) -> ModelContainer {
        // Choose `.none` explicitly. The default, `.automatic`, would start syncing
        // as soon as an iCloud entitlement shows up.
        let cloudKitDatabase: ModelConfiguration.CloudKitDatabase =
            isCloudSyncEnabled && !inMemory ? .private(cloudKitContainerIdentifier) : .none

        let configuration: ModelConfiguration
        if !inMemory, let storeURL = sharedStoreURL {
            moveLegacyStoreIfNeeded(to: storeURL)
            configuration = ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: cloudKitDatabase)
        } else {
            configuration = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: inMemory,
                cloudKitDatabase: cloudKitDatabase
            )
        }

        do {
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            fatalError("Could not create the model container: \(error)")
        }
    }

    /// The store inside the App Group container, or `nil` if the group isn't available.
    private static var sharedStoreURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)?
            .appending(path: "Library/Application Support/AtomicWill.store")
    }

    /// Earlier versions kept the store in the app's own container, which the widget can't read.
    /// Moves it, with its `-wal` and `-shm` side files, into the App Group. The move deletes the
    /// old store, so this only happens once. The widget can't see the app's container, so it never moves anything.
    private static func moveLegacyStoreIfNeeded(to destination: URL) {
        let fileManager = FileManager.default
        try? fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)

        let legacy = URL.applicationSupportDirectory.appending(path: "default.store")
        guard fileManager.fileExists(atPath: legacy.path(percentEncoded: false)) else { return }

        for suffix in ["", "-wal", "-shm"] {
            let source = URL(filePath: legacy.path(percentEncoded: false) + suffix)
            let target = URL(filePath: destination.path(percentEncoded: false) + suffix)
            // A widget may have created an empty store before the app's first launch; the old data wins.
            try? fileManager.removeItem(at: target)
            try? fileManager.moveItem(at: source, to: target)
        }
    }
}
