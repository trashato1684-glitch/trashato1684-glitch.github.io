import SwiftUI

/// Conseils pour aller chercher les points du jour : les actions qui rapportent le plus pour le moins d'effort,
/// calculées sur la note du jour. Trois au plus, la plus rentable en premier.
/// Affichés en alternance dans la ligne bleue de la tuile Dayscore de l'Accueil.
struct PointTip: Identifiable {
    enum Action {
        case meal(Meal)
        case card(Card)
        case joker(JokerDraw)
        case steps
    }

    let id: String
    let symbol: String
    let color: Color
    let title: String
    let detail: String
    let points: Int
    /// Effort estimé, pour classer les suggestions (points par minute).
    let minutes: Int
    let action: Action

    var efficiency: Double { Double(points) / Double(max(5, minutes)) }
    /// Le conseil en une phrase, pour la ligne de l'Accueil.
    let advice: String
}

enum PointCoach {
    /// Marche : environ 100 pas par minute.
    private static let stepsPerMinute = 100

    static func tips(parts: Dayscore.Parts, deck: TrainingDeckState, cards: [Card], logs: [SessionLog],
                     meals: [Meal], todayMeals: [MealLog], joker: JokerDraw?, steps: Int,
                     now: Date = .now) -> [PointTip] {
        let hour = Calendar.current.component(.hour, from: now)
        guard parts.total < 100 || joker != nil else { return [] }
        var tips: [PointTip] = []
        let doneToday = logs.contains { Calendar.current.isDateInToday($0.date) }

        // Séance du jour pas encore faite : la carte du jour.
        if !doneToday, hour < 22, let card = deck.front {
            tips.append(PointTip(id: "session", symbol: "dumbbell.fill", color: card.palette.b,
                                 title: "Jouer \(card.name)", detail: "\(card.targetMinutes) min",
                                 points: parts.sessionLeft, minutes: card.targetMinutes, action: .card(card),
                                 advice: "Conseil : joue \(card.name) (\(card.targetMinutes) min), jusqu’à +\(parts.sessionLeft) pts"))
        }

        // Repas : le plat du deck qui fait gagner le plus de points (protéines, calories dans la cible).
        let kcal: Int = todayMeals.reduce(0) { $0 + $1.kcal }
        let protein: Int = todayMeals.reduce(0) { $0 + $1.protein }
        let base = Dayscore.foodPoints(kcal: kcal, protein: protein, hasMeals: !todayMeals.isEmpty)
        // Écrit pas à pas (et non en une seule chaîne) : le compilateur vérifie plus vite.
        var best: (meal: Meal, gain: Int)? = nil
        for m in meals {
            let after: Int = Dayscore.foodPoints(kcal: kcal + m.kcal, protein: protein + m.protein, hasMeals: true)
            let gain: Int = after - base
            guard gain > 0 else { continue }
            if let current = best {
                let better: Bool = gain > current.gain || (gain == current.gain && m.protein > current.meal.protein)
                if better { best = (m, gain) }
            } else {
                best = (m, gain)
            }
        }
        if let best {
            tips.append(PointTip(id: "meal", symbol: "fork.knife", color: Theme.sun,
                                 title: "Manger \(best.meal.name)",
                                 detail: "\(best.meal.protein) g de protéines · \(best.meal.kcal) kcal",
                                 points: best.gain, minutes: max(10, best.meal.minutes), action: .meal(best.meal),
                                 advice: "Conseil : mange \(best.meal.name), +\(best.gain) pts"))
        }

        // Pas : le temps de marche qu'il reste pour boucler l'objectif.
        let goal = Dayscore.goals.steps
        if parts.steps < Dayscore.stepsMax, hour < 22 {
            let left = max(0, goal - steps)
            let blocks: Double = (Double(left) / Double(stepsPerMinute) / 5).rounded(.up)
            let minutes: Int = max(5, Int(blocks) * 5)
            tips.append(PointTip(id: "steps", symbol: "figure.walk", color: Theme.cyan,
                                 title: "Marcher \(minutes) min",
                                 detail: "≈ \(left.formatted(.number.locale(Theme.fr))) pas pour finir ton objectif",
                                 points: parts.stepsLeft, minutes: minutes, action: .steps,
                                 advice: "Conseil : marche \(minutes) min pour finir tes pas, +\(parts.stepsLeft) pts"))
        }

        // Joker du jour : un défi court qui rapporte un bonus.
        if let joker, let c = joker.challenge {
            tips.append(PointTip(id: "joker", symbol: "suit.club.fill", color: Theme.lilac,
                                 title: "Relever le Joker",
                                 detail: c.title,
                                 points: c.bonus, minutes: 10, action: .joker(joker),
                                 advice: "Conseil : relève le Joker « \(c.title) », +\(c.bonus) pts"))
        }

        // Séance faite mais note moyenne : une carte Mind complète remplace la note de séance.
        if doneToday, parts.sessionLeft >= 8, hour < 23,
           let mind = cards.first(where: { $0.isRest && deck.playedOn[$0.key] == nil }) {
            tips.append(PointTip(id: "mind", symbol: "wind", color: mind.palette.b,
                                 title: "Séance \(mind.name)",
                                 detail: "\(mind.targetMinutes) min · ta meilleure séance du jour compte",
                                 points: parts.sessionLeft, minutes: mind.targetMinutes, action: .card(mind),
                                 advice: "Conseil : une séance \(mind.name) de \(mind.targetMinutes) min, jusqu’à +\(parts.sessionLeft) pts"))
        }

        let useful: [PointTip] = tips.filter { $0.points > 0 }
        let ranked: [PointTip] = useful.sorted { $0.efficiency > $1.efficiency }
        return Array(ranked.prefix(3))
    }
}
