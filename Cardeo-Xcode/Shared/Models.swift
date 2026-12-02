import Foundation
import SwiftData

/// Une carte du Training deck (Push, Pull, Legs, Upper, Lower, Rest…).
@Model
final class Card {
    var key: String
    var name: String
    var subtitle: String
    var isRest: Bool
    var hexA: String
    var hexB: String
    var hexC: String
    var position: Int
    var targetMinutes: Int
    var goal: String
    /// Étapes de méditation pour les cartes Rest : une ligne par étape, « Titre|secondes ».
    var restSteps: String
    /// Icône choisie (nil = celle par défaut de la carte).
    var motif: String? = nil
    /// Catégorie : cardio, muscu ou focus (nil = déduite de isRest).
    var category: String? = nil
    @Relationship(deleteRule: .cascade, inverse: \Exercise.card)
    var exercises: [Exercise] = []

    init(key: String, name: String, subtitle: String, isRest: Bool,
         hexA: String, hexB: String, hexC: String, position: Int,
         targetMinutes: Int, goal: String, restSteps: String = "") {
        self.key = key
        self.name = name
        self.subtitle = subtitle
        self.isRest = isRest
        self.hexA = hexA
        self.hexB = hexB
        self.hexC = hexC
        self.position = position
        self.targetMinutes = targetMinutes
        self.goal = goal
        self.restSteps = restSteps
    }

    var sortedExercises: [Exercise] { exercises.sorted { $0.position < $1.position } }
    var palette: CardPalette { CardPalette(a: hexA, b: hexB, c: hexC) }

    var steps: [(title: String, seconds: Int)] {
        restSteps.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "|", maxSplits: 1).map(String.init)
            guard parts.count == 2, let s = Int(parts[1]) else { return nil }
            return (title: parts[0], seconds: s)
        }
    }
}

@Model
final class Exercise {
    var name: String
    var position: Int
    var restSeconds: Int
    /// Les exercices consécutifs qui partagent le même groupe forment un superset.
    var group: String?
    @Attribute(.externalStorage) var photo: Data?
    var card: Card?
    @Relationship(deleteRule: .cascade, inverse: \PlannedSet.exercise)
    var sets: [PlannedSet] = []

    init(name: String, position: Int, restSeconds: Int, group: String? = nil) {
        self.name = name
        self.position = position
        self.restSeconds = restSeconds
        self.group = group
    }

    var sortedSets: [PlannedSet] { sets.sorted { $0.position < $1.position } }
}

@Model
final class PlannedSet {
    var position: Int
    var reps: String
    var kg: Double
    var exercise: Exercise?

    init(position: Int, reps: String, kg: Double) {
        self.position = position
        self.reps = reps
        self.kg = kg
    }
}

/// Une séance terminée (muscu ou Rest).
@Model
final class SessionLog {
    var date: Date
    var cardKey: String
    var cardName: String
    var volume: Double
    var durationSeconds: Int
    var setsDone: Int
    var setsTotal: Int
    var score: Int

    init(date: Date, cardKey: String, cardName: String, volume: Double,
         durationSeconds: Int, setsDone: Int, setsTotal: Int, score: Int) {
        self.date = date
        self.cardKey = cardKey
        self.cardName = cardName
        self.volume = volume
        self.durationSeconds = durationSeconds
        self.setsDone = setsDone
        self.setsTotal = setsTotal
        self.score = score
    }
}

/// Une série validée pendant une séance : sert à l'historique, aux records et aux suggestions de charge.
@Model
final class SetLog {
    /// Même date pour toutes les séries d'une séance (= date du SessionLog).
    var date: Date
    var cardKey: String
    /// Nom de l'exercice tel qu'il était pendant la séance.
    var exercise: String
    var setIndex: Int
    /// Nombre de séries prévues pour l'exercice ce jour-là.
    var setsPlanned: Int
    var reps: Int
    var kg: Double

    init(date: Date, cardKey: String, exercise: String, setIndex: Int, setsPlanned: Int, reps: Int, kg: Double) {
        self.date = date
        self.cardKey = cardKey
        self.exercise = exercise
        self.setIndex = setIndex
        self.setsPlanned = setsPlanned
        self.reps = reps
        self.kg = kg
    }
}

/// Une pesée notée à la main (en plus de celles d'Apple Santé).
@Model
final class WeightLog {
    var date: Date
    var kg: Double

    init(date: Date, kg: Double) {
        self.date = date
        self.kg = kg
    }
}

/// Une carte du Meal deck.
@Model
final class Meal {
    var key: String
    var name: String
    var detail: String
    var kcal: Int
    var protein: Int
    var carbs: Int
    var fat: Int
    var hexA: String
    var hexB: String
    var hexC: String
    var position: Int
    var minutes: Int
    /// Une ligne par ingrédient, « Nom|Quantité ».
    var ingredients: String
    /// Une ligne par étape, « Titre|Texte ».
    var steps: String
    var tagline: String? = nil
    var portions: String? = nil
    @Attribute(.externalStorage) var photo: Data? = nil

    init(key: String, name: String, detail: String, kcal: Int, protein: Int, carbs: Int, fat: Int,
         hexA: String, hexB: String, hexC: String, position: Int, minutes: Int,
         ingredients: String, steps: String) {
        self.key = key
        self.name = name
        self.detail = detail
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.hexA = hexA
        self.hexB = hexB
        self.hexC = hexC
        self.position = position
        self.minutes = minutes
        self.ingredients = ingredients
        self.steps = steps
    }

    var palette: CardPalette { CardPalette(a: hexA, b: hexB, c: hexC) }

    var ingredientList: [(name: String, qty: String)] {
        Meal.pairs(ingredients).map { (name: $0.0, qty: $0.1) }
    }
    var stepList: [(title: String, text: String)] {
        Meal.pairs(steps).map { (title: $0.0, text: $0.1) }
    }

    static func pairs(_ raw: String) -> [(String, String)] {
        raw.split(separator: "\n").map { line in
            let p = line.split(separator: "|", maxSplits: 1).map(String.init)
            return (p.first ?? "", p.count > 1 ? p[1] : "")
        }
    }
}

@Model
final class MealLog {
    var date: Date
    var mealKey: String
    var name: String
    var kcal: Int
    var protein: Int

    init(date: Date, mealKey: String, name: String, kcal: Int, protein: Int) {
        self.date = date
        self.mealKey = mealKey
        self.name = name
        self.kcal = kcal
        self.protein = protein
    }
}

enum CardCategory: String, CaseIterable, Identifiable {
    case cardio, muscu, focus
    var id: String { rawValue }
    var label: String {
        switch self {
        case .cardio: return "Cardio"
        case .muscu: return "Hypertrophie"
        case .focus: return "Focus"
        }
    }
}

extension Card {
    /// Catégorie de la carte. Les cartes Focus ouvrent la méditation guidée.
    var categoryKind: CardCategory {
        if let raw = category, let kind = CardCategory(rawValue: raw) { return kind }
        return isRest ? .focus : .muscu
    }
}
