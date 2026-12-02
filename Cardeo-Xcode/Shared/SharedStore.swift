import Foundation
import SwiftData

/// Données partagées entre l'appli et ses widgets (App Group).
enum SharedStore {
    /// Doit correspondre à l'App Group coché sur les deux cibles dans Xcode.
    static let groupID = "group.com.yanncoindreau.cardeo"

    static let schema = Schema([Card.self, Exercise.self, PlannedSet.self, SessionLog.self, Meal.self, MealLog.self,
                                 SetLog.self, WeightLog.self])

    /// Emplacement de la base dans l'App Group (nil si l'App Group n'est pas configuré).
    static var storeURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appending(path: "Cardeo.store")
    }

    static func makeContainer() -> ModelContainer {
        if let url = storeURL {
            moveOldStoreIfNeeded(to: url)
            let config = ModelConfiguration(schema: schema, url: url)
            if let container = try? ModelContainer(for: schema, configurations: [config]) {
                return container
            }
        }
        // Sans App Group : base locale de l'appli (les widgets n'y auront pas accès).
        return try! ModelContainer(for: schema)
    }

    /// Reprend l'historique de l'ancienne version (base « default.store » de l'appli) au premier lancement.
    private static func moveOldStoreIfNeeded(to url: URL) {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        let old = URL.applicationSupportDirectory.appending(path: "default.store")
        guard fm.fileExists(atPath: old.path(percentEncoded: false)) else { return }
        try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        for suffix in ["", "-shm", "-wal"] {
            let from = URL(fileURLWithPath: old.path(percentEncoded: false) + suffix)
            let to = URL(fileURLWithPath: url.path(percentEncoded: false) + suffix)
            if fm.fileExists(atPath: from.path(percentEncoded: false)) { try? fm.copyItem(at: from, to: to) }
        }
    }
}

extension UserDefaults {
    /// Réglages partagés avec les widgets (ordre du deck de la semaine).
    static let cardeo = UserDefaults(suiteName: SharedStore.groupID) ?? .standard
}
