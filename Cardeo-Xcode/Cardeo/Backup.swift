import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Sauvegarde complète de Cardeo dans un fichier JSON (cartes, programmes, photos, historique, repas, pesées).
struct BackupData: Codable {
    var version = 1
    var exportedAt: Date
    var cards: [CardDTO]
    var sessions: [SessionDTO]
    var setLogs: [SetLogDTO]
    var meals: [MealDTO]
    var mealLogs: [MealLogDTO]
    var weights: [WeightDTO]
    var settings: [String: String]

    struct CardDTO: Codable {
        var key, name, subtitle: String
        var isRest: Bool
        var hexA, hexB, hexC: String
        var position, targetMinutes: Int
        var goal, restSteps: String
        var motif, category: String?
        var exercises: [ExerciseDTO]
    }

    struct ExerciseDTO: Codable {
        var name: String
        var position, restSeconds: Int
        var group: String?
        var photo: Data?
        var sets: [SetDTO]
    }

    struct SetDTO: Codable {
        var position: Int
        var reps: String
        var kg: Double
    }

    struct SessionDTO: Codable {
        var date: Date
        var cardKey, cardName: String
        var volume: Double
        var durationSeconds, setsDone, setsTotal, score: Int
    }

    struct SetLogDTO: Codable {
        var date: Date
        var cardKey, exercise: String
        var setIndex, setsPlanned, reps: Int
        var kg: Double
    }

    struct MealDTO: Codable {
        var key, name, detail: String
        var kcal, protein, carbs, fat: Int
        var hexA, hexB, hexC: String
        var position, minutes: Int
        var ingredients, steps: String
        var tagline, portions: String?
        var photo: Data?
    }

    struct MealLogDTO: Codable {
        var date: Date
        var mealKey, name: String
        var kcal, protein: Int
    }

    struct WeightDTO: Codable {
        var date: Date
        var kg: Double
    }
}

enum Backup {
    /// Réglages copiés dans la sauvegarde (UserDefaults standard).
    private static let settingKeys = ["userName", "goalKcal", "goalProtein", "goalWeight"]

    static func filename(_ date: Date = .now) -> String {
        "Cardeo-sauvegarde-" + date.formatted(.iso8601.year().month().day())
    }

    static func make(_ context: ModelContext) throws -> Data {
        let cards = try context.fetch(FetchDescriptor<Card>(sortBy: [SortDescriptor(\.position)]))
        let backup = BackupData(
            exportedAt: .now,
            cards: cards.map { c in
                BackupData.CardDTO(
                    key: c.key, name: c.name, subtitle: c.subtitle, isRest: c.isRest,
                    hexA: c.hexA, hexB: c.hexB, hexC: c.hexC, position: c.position,
                    targetMinutes: c.targetMinutes, goal: c.goal, restSteps: c.restSteps,
                    motif: c.motif, category: c.category,
                    exercises: c.sortedExercises.map { e in
                        BackupData.ExerciseDTO(
                            name: e.name, position: e.position, restSeconds: e.restSeconds, group: e.group,
                            photo: e.photo,
                            sets: e.sortedSets.map { BackupData.SetDTO(position: $0.position, reps: $0.reps, kg: $0.kg) })
                    })
            },
            sessions: try context.fetch(FetchDescriptor<SessionLog>()).map {
                BackupData.SessionDTO(date: $0.date, cardKey: $0.cardKey, cardName: $0.cardName, volume: $0.volume,
                                      durationSeconds: $0.durationSeconds, setsDone: $0.setsDone,
                                      setsTotal: $0.setsTotal, score: $0.score)
            },
            setLogs: try context.fetch(FetchDescriptor<SetLog>()).map {
                BackupData.SetLogDTO(date: $0.date, cardKey: $0.cardKey, exercise: $0.exercise, setIndex: $0.setIndex,
                                     setsPlanned: $0.setsPlanned, reps: $0.reps, kg: $0.kg)
            },
            meals: try context.fetch(FetchDescriptor<Meal>(sortBy: [SortDescriptor(\.position)])).map { m in
                BackupData.MealDTO(key: m.key, name: m.name, detail: m.detail, kcal: m.kcal, protein: m.protein,
                                   carbs: m.carbs, fat: m.fat, hexA: m.hexA, hexB: m.hexB, hexC: m.hexC,
                                   position: m.position, minutes: m.minutes, ingredients: m.ingredients,
                                   steps: m.steps, tagline: m.tagline, portions: m.portions, photo: m.photo)
            },
            mealLogs: try context.fetch(FetchDescriptor<MealLog>()).map {
                BackupData.MealLogDTO(date: $0.date, mealKey: $0.mealKey, name: $0.name, kcal: $0.kcal, protein: $0.protein)
            },
            weights: try context.fetch(FetchDescriptor<WeightLog>()).map {
                BackupData.WeightDTO(date: $0.date, kg: $0.kg)
            },
            settings: Dictionary(uniqueKeysWithValues: settingKeys.compactMap { key in
                UserDefaults.standard.object(forKey: key).map { (key, "\($0)") }
            })
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(backup)
    }

    static func read(_ data: Data) throws -> BackupData {
        try JSONDecoder().decode(BackupData.self, from: data)
    }

    /// Remplace toutes les données de l'appli par celles de la sauvegarde.
    static func restore(_ backup: BackupData, into context: ModelContext) throws {
        // Les cartes emportent leurs exercices et leurs séries ; on nettoie ensuite les restes éventuels.
        for card in try context.fetch(FetchDescriptor<Card>()) { context.delete(card) }
        try context.save()
        for x in try context.fetch(FetchDescriptor<Exercise>()) { context.delete(x) }
        for x in try context.fetch(FetchDescriptor<PlannedSet>()) { context.delete(x) }
        for x in try context.fetch(FetchDescriptor<SessionLog>()) { context.delete(x) }
        for x in try context.fetch(FetchDescriptor<SetLog>()) { context.delete(x) }
        for x in try context.fetch(FetchDescriptor<Meal>()) { context.delete(x) }
        for x in try context.fetch(FetchDescriptor<MealLog>()) { context.delete(x) }
        for x in try context.fetch(FetchDescriptor<WeightLog>()) { context.delete(x) }
        try context.save()

        for c in backup.cards {
            let card = Card(key: c.key, name: c.name, subtitle: c.subtitle, isRest: c.isRest,
                            hexA: c.hexA, hexB: c.hexB, hexC: c.hexC, position: c.position,
                            targetMinutes: c.targetMinutes, goal: c.goal, restSteps: c.restSteps)
            card.motif = c.motif
            card.category = c.category
            context.insert(card)
            for e in c.exercises {
                let exercise = Exercise(name: e.name, position: e.position, restSeconds: e.restSeconds, group: e.group)
                exercise.photo = e.photo
                context.insert(exercise)
                exercise.card = card
                for s in e.sets {
                    let set = PlannedSet(position: s.position, reps: s.reps, kg: s.kg)
                    context.insert(set)
                    set.exercise = exercise
                }
            }
        }
        for s in backup.sessions {
            context.insert(SessionLog(date: s.date, cardKey: s.cardKey, cardName: s.cardName, volume: s.volume,
                                      durationSeconds: s.durationSeconds, setsDone: s.setsDone,
                                      setsTotal: s.setsTotal, score: s.score))
        }
        for s in backup.setLogs {
            context.insert(SetLog(date: s.date, cardKey: s.cardKey, exercise: s.exercise, setIndex: s.setIndex,
                                  setsPlanned: s.setsPlanned, reps: s.reps, kg: s.kg))
        }
        for m in backup.meals {
            let meal = Meal(key: m.key, name: m.name, detail: m.detail, kcal: m.kcal, protein: m.protein,
                            carbs: m.carbs, fat: m.fat, hexA: m.hexA, hexB: m.hexB, hexC: m.hexC,
                            position: m.position, minutes: m.minutes, ingredients: m.ingredients, steps: m.steps)
            meal.tagline = m.tagline
            meal.portions = m.portions
            meal.photo = m.photo
            context.insert(meal)
        }
        for l in backup.mealLogs {
            context.insert(MealLog(date: l.date, mealKey: l.mealKey, name: l.name, kcal: l.kcal, protein: l.protein))
        }
        for w in backup.weights {
            context.insert(WeightLog(date: w.date, kg: w.kg))
        }
        try context.save()

        // Réglages, et files des decks remises à zéro (elles se reconstruisent toutes seules).
        for (key, value) in backup.settings {
            if let n = Int(value) { UserDefaults.standard.set(n, forKey: key) }
            else if let d = Double(value) { UserDefaults.standard.set(d, forKey: key) }
            else { UserDefaults.standard.set(value, forKey: key) }
        }
        for key in ["trainingQueue", "trainingQueueWeek", "trainingSettled"] {
            UserDefaults.cardeo.removeObject(forKey: key)
        }
        for key in ["mealQueue", "mealSettled"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}

/// Fichier JSON pour l'export (fenêtre « Enregistrer dans Fichiers »).
struct BackupFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
