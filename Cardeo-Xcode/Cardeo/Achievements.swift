import SwiftUI
import SwiftData
import Observation
import WidgetKit

// MARK: - Catalogue

/// Univers d'un succès : donne la couleur de sa médaille.
enum AchievementFamily: String {
    case move, calm, strength, food, rhythm, exploit

    var label: String {
        switch self {
        case .move: return "Marche"
        case .calm: return "Calme"
        case .strength: return "Force"
        case .food: return "Nutrition"
        case .rhythm: return "Régularité"
        case .exploit: return "Exploits"
        }
    }

    /// Trois couleurs de la DA (claire, principale, profonde). Chaque univers garde une seule teinte
    /// dominante qu'aucun autre ne partage, pour qu'on reconnaisse une famille d'un coup d'œil :
    /// bleu (marche), violet (calme), rouge (force), jaune (nutrition), magenta (régularité),
    /// et un nacré multicolore réservé aux exploits, plus rares.
    var palette: (Color, Color, Color) {
        switch self {
        case .move: return (Theme.cyan, Theme.electric, Color(hex: "0A1A8F"))
        case .calm: return (Theme.lilac, Theme.violet, Color(hex: "35106E"))
        case .strength: return (Color(hex: "FF6A3D"), Theme.ember, Color(hex: "7A0E06"))
        case .food: return (Color(hex: "FFE680"), Theme.sun, Color(hex: "C47800"))
        case .rhythm: return (Color(hex: "FF8FCB"), Theme.magenta, Color(hex: "6B0A40"))
        case .exploit: return (Theme.cyan, Theme.lilac, Theme.sun)
        }
    }

    /// Deux couleurs principales (fonds, barres de progression).
    var colors: (Color, Color) { (palette.0, palette.1) }
}

struct Achievement: Identifiable {
    enum Kind { case weekly, once, tiered }

    let id: String
    let title: String
    let symbol: String
    let family: AchievementFamily
    let kind: Kind
    /// Comment l'obtenir. Pour un succès à paliers : un texte par palier (bronze, argent, or).
    let details: [String]
    /// Seuils des paliers (bronze, argent, or), dans l'unité de `unit`.
    var thresholds: [Double] = []
    var unit: String = ""
    /// Points bonus ajoutés au Dayscore du jour où il est obtenu (un par palier si besoin).
    let bonus: [Int]

    func detail(tier: Int) -> String { details[min(max(0, tier), details.count - 1)] }
    func bonus(tier: Int) -> Int { bonus[min(max(0, tier), bonus.count - 1)] }

    static let tierNames = ["Bronze", "Argent", "Or"]
    /// Couleur du nom du palier (texte) : orangé, lavande, jaune — dans la palette Cardeo.
    static let tierColors: [Color] = [Color(hex: "FF9A5A"), Theme.lilac, Theme.sun]
}

enum Achievements {
    // Hebdomadaires faciles : +2 au Dayscore.
    // Hebdomadaires exigeants : +5. Exploits et paliers : de +5 à +10.
    static let all: [Achievement] = [
        Achievement(id: "firstSession", title: "Premier pas", symbol: "figure.run", family: .rhythm, kind: .weekly,
                    details: ["Ta première séance de la semaine."], bonus: [2]),
        Achievement(id: "walker", title: "Marcheur", symbol: "figure.walk", family: .move, kind: .weekly,
                    details: ["10 000 pas en une journée."], bonus: [2]),
        Achievement(id: "zen", title: "Zen", symbol: "wind", family: .calm, kind: .weekly,
                    details: ["Une séance Mind terminée."], bonus: [2]),
        Achievement(id: "wellFed", title: "Bien nourri", symbol: "fork.knife", family: .food, kind: .weekly,
                    details: ["3 repas notés le même jour."], bonus: [2]),
        Achievement(id: "protein", title: "Protéiné", symbol: "bolt.heart.fill", family: .food, kind: .weekly,
                    details: ["Ton objectif de protéines atteint dans la journée."], bonus: [2]),
        Achievement(id: "goodNight", title: "Bonne nuit", symbol: "moon.zzz.fill", family: .calm, kind: .weekly,
                    details: ["Une nuit de 7 h 30 ou plus."], bonus: [2]),
        Achievement(id: "trio", title: "Trio", symbol: "3.circle.fill", family: .rhythm, kind: .weekly,
                    details: ["3 séances dans la semaine."], bonus: [2]),

        Achievement(id: "heavier", title: "Plus lourd", symbol: "scalemass.fill", family: .strength, kind: .weekly,
                    details: ["Soulever plus lourd que la dernière fois sur un exercice."], bonus: [5]),
        Achievement(id: "faster", title: "Plus rapide", symbol: "stopwatch.fill", family: .strength, kind: .weekly,
                    details: ["Finir une séance de muscu plus vite que la dernière fois, sans faire moins de séries."], bonus: [5]),
        Achievement(id: "fullDeck", title: "Deck complet", symbol: "rectangle.stack.fill", family: .rhythm, kind: .weekly,
                    details: ["Toutes les cartes du Fitness Deck jouées dans la semaine."], bonus: [5]),
        Achievement(id: "walkWeek", title: "Semaine de marche", symbol: "shoeprints.fill", family: .move, kind: .weekly,
                    details: ["70 000 pas en une semaine."], bonus: [5]),
        Achievement(id: "flawless", title: "Sans faute", symbol: "checkmark.seal.fill", family: .strength, kind: .weekly,
                    details: ["Une séance notée 90 ou plus."], bonus: [5]),
        Achievement(id: "consistency", title: "Constance", symbol: "chart.line.uptrend.xyaxis", family: .rhythm, kind: .weekly,
                    details: ["Un Dayscore de 70 ou plus chaque jour de la semaine."], bonus: [5]),

        Achievement(id: "beyond100", title: "Au-delà de 100", symbol: "sparkles", family: .exploit, kind: .once,
                    details: ["Dépasser 100 au Dayscore pour la première fois."], bonus: [5]),
        Achievement(id: "goalWeight", title: "Objectif atteint", symbol: "target", family: .exploit, kind: .once,
                    details: ["Atteindre ton poids visé."], bonus: [10]),

        Achievement(id: "flame", title: "Flamme", symbol: "flame.fill", family: .rhythm, kind: .tiered,
                    details: ["7 jours de séances d’affilée.", "30 jours de séances d’affilée.", "100 jours de séances d’affilée."],
                    thresholds: [7, 30, 100], unit: "jours", bonus: [5, 8, 10]),
        Achievement(id: "records", title: "Recordman", symbol: "trophy.fill", family: .strength, kind: .tiered,
                    details: ["Battre un record.", "Battre 10 records.", "Battre 50 records."],
                    thresholds: [1, 10, 50], unit: "records", bonus: [5, 8, 10]),
        Achievement(id: "tonnage", title: "Tonnage", symbol: "dumbbell.fill", family: .strength, kind: .tiered,
                    details: ["10 tonnes soulevées au total.", "100 tonnes soulevées au total.", "1 000 tonnes soulevées au total."],
                    thresholds: [10, 100, 1000], unit: "t", bonus: [5, 8, 10]),
        Achievement(id: "sessions", title: "Assidu", symbol: "calendar.badge.checkmark", family: .rhythm, kind: .tiered,
                    details: ["25 séances.", "100 séances.", "365 séances."],
                    thresholds: [25, 100, 365], unit: "séances", bonus: [5, 8, 10]),
        Achievement(id: "calmMind", title: "Esprit calme", symbol: "leaf.fill", family: .calm, kind: .tiered,
                    details: ["1 h de méditation au total.", "10 h de méditation au total.", "50 h de méditation au total."],
                    thresholds: [1, 10, 50], unit: "h", bonus: [5, 8, 10]),
        Achievement(id: "globetrotter", title: "Globe-trotteur", symbol: "globe.europe.africa.fill", family: .move, kind: .tiered,
                    details: ["100 km de marche.", "1 000 km de marche.", "5 000 km de marche."],
                    thresholds: [100, 1000, 5000], unit: "km", bonus: [5, 8, 10]),
        Achievement(id: "summit", title: "Sommet", symbol: "mountain.2.fill", family: .exploit, kind: .tiered,
                    details: ["Un Dayscore de 90.", "Un Dayscore de 100.", "Un Dayscore de 110."],
                    thresholds: [90, 100, 110], unit: "pts", bonus: [5, 8, 10]),
        Achievement(id: "joker", title: "Joker", symbol: "suit.spade.fill", family: .exploit, kind: .tiered,
                    details: ["Relever un défi Joker.", "Relever 10 défis Joker.", "Relever 30 défis Joker."],
                    thresholds: [1, 10, 30], unit: "jokers", bonus: [5, 8, 10]),
        Achievement(id: "ritual", title: "Rituel", symbol: "repeat.circle.fill", family: .rhythm, kind: .tiered,
                    details: ["4 semaines de deck complet d’affilée.", "12 semaines de deck complet d’affilée.", "52 semaines de deck complet d’affilée."],
                    thresholds: [4, 12, 52], unit: "semaines", bonus: [5, 8, 10])
    ]

    static func find(_ id: String) -> Achievement? { all.first { $0.id == id } }
}

// MARK: - Succès obtenus

struct Unlock: Codable, Identifiable, Equatable {
    let achievementID: String
    /// Palier (0 = bronze, 1 = argent, 2 = or ; 0 pour les autres).
    let tier: Int
    /// Semaine d'obtention pour les succès hebdomadaires.
    let week: String?
    let date: Date

    /// Clé unique : un succès hebdo par semaine, un palier une seule fois, un exploit une seule fois.
    var id: String {
        if let week { return "\(achievementID)@\(week)" }
        return "\(achievementID)#\(tier)"
    }

    var achievement: Achievement? { Achievements.find(achievementID) }
}

/// Données lues pour calculer les succès.
struct AchievementInput {
    var cards: [Card]
    var logs: [SessionLog]
    var setLogs: [SetLog]
    var meals: [MealLog]
    var latestWeight: Double?
    var goalWeight: Double
    var goalProtein: Int
    var lastNightSleep: Double?
}

// MARK: - Centre des succès

/// Calcule les succès, garde ceux obtenus, ajoute leurs points bonus au Dayscore
/// et annonce les nouveaux (célébration + partage).
@MainActor
@Observable
final class AchievementCenter {
    static let shared = AchievementCenter()

    private(set) var unlocks: [Unlock] = []
    /// Nouveaux succès à célébrer, dans l'ordre.
    var pending: [Unlock] = []
    /// Nombre de pages plein écran ouvertes (carte, repas) : on attend leur fermeture pour célébrer.
    var coverDepth = 0

    private let storageKey = "achievementUnlocks"
    private let initializedKey = "achievementsInitialized"

    private init() {
        if let data = UserDefaults.cardeo.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode([Unlock].self, from: data) {
            unlocks = saved
        }
    }

    /// Les plus récents d'abord.
    var recent: [Unlock] { unlocks.sorted { $0.date > $1.date } }

    func isUnlocked(_ id: String, tier: Int = 0) -> Bool {
        unlocks.contains { $0.achievementID == id && $0.tier == tier && $0.week == nil }
    }

    func unlockedThisWeek(_ id: String) -> Bool {
        let week = Week.id()
        return unlocks.contains { $0.achievementID == id && $0.week == week }
    }

    /// Nombre de semaines où ce succès hebdomadaire a été obtenu.
    func weeksCount(_ id: String) -> Int {
        unlocks.filter { $0.achievementID == id && $0.week != nil }.count
    }

    /// Plus haut palier obtenu (-1 si aucun).
    func bestTier(_ id: String) -> Int {
        unlocks.filter { $0.achievementID == id && $0.week == nil }.map(\.tier).max() ?? -1
    }

    func evaluate(_ input: AchievementInput) {
        Dayscore.syncGoals()
        let found = Self.compute(input)
        let known = Set(unlocks.map(\.id))
        let fresh = found.filter { !known.contains($0.id) }
        guard !fresh.isEmpty else { return }
        // Tout premier calcul : l'historique débloque des succès d'un coup.
        // On les range sans célébration ni bonus, pour ne pas fausser la note du jour.
        let firstRun = !UserDefaults.cardeo.bool(forKey: initializedKey)
        unlocks += fresh
        save()
        UserDefaults.cardeo.set(true, forKey: initializedKey)
        guard !firstRun else { return }
        for u in fresh {
            if let a = u.achievement { Dayscore.addAchievementBonus(a.bonus(tier: u.tier), on: u.date) }
        }
        pending += fresh.sorted { $0.date < $1.date }
        WidgetCenter.shared.reloadAllTimelines()
        // Un bonus peut faire dépasser 100 : on vérifie aussitôt les succès qui en dépendent.
        evaluate(input)
    }

    /// Efface tous les succès (historique remis à zéro).
    func reset() {
        unlocks = []
        pending = []
        UserDefaults.cardeo.removeObject(forKey: storageKey)
        UserDefaults.cardeo.removeObject(forKey: initializedKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func popPending() -> Unlock? {
        guard !pending.isEmpty else { return nil }
        return pending.removeFirst()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(unlocks) {
            UserDefaults.cardeo.set(data, forKey: storageKey)
        }
    }

    // MARK: Progression (écran Profil)

    /// Valeur actuelle d'un succès à paliers (jours, records, tonnes…).
    static func progress(of id: String, _ input: AchievementInput) -> Double {
        switch id {
        case "flame": return Double(bestStreak(input.logs))
        case "records": return Double(recordsCount(input.setLogs))
        case "tonnage": return input.logs.reduce(0) { $0 + $1.volume } / 1000
        case "sessions": return Double(input.logs.count)
        case "calmMind": return Double(restSeconds(input)) / 3600
        case "globetrotter": return Double(Dayscore.stepsByDay.values.reduce(0, +)) * 0.00075
        case "summit": return Double(bestDayscore(input))
        case "ritual": return Double(bestCompleteWeeksRun(input))
        case "joker": return Double(JokerCenter.shared.completed)
        default: return 0
        }
    }

    // MARK: Calcul

    static func compute(_ input: AchievementInput) -> [Unlock] {
        let cal = Calendar.current
        let week = Week.id()
        let weekStart = Week.start()
        let weekDays = Week.days().filter { $0 <= .now }
        let weekLogs = input.logs.filter { $0.date >= weekStart }.sorted { $0.date < $1.date }
        let restKeys = Set(input.cards.filter(\.isRest).map(\.key))
        var out: [Unlock] = []

        func weekly(_ id: String, _ date: Date?) {
            if let date { out.append(Unlock(achievementID: id, tier: 0, week: week, date: date)) }
        }

        weekly("firstSession", weekLogs.first?.date)
        weekly("trio", weekLogs.count >= 3 ? weekLogs[2].date : nil)
        weekly("zen", weekLogs.first { restKeys.contains($0.cardKey) }?.date)
        weekly("flawless", weekLogs.first { $0.score >= 90 }?.date)

        // Deck complet : la séance qui joue la dernière carte manquante.
        if !input.cards.isEmpty {
            var played = Set<String>()
            let all = Set(input.cards.map(\.key))
            for log in weekLogs {
                played.insert(log.cardKey)
                if all.isSubset(of: played) { weekly("fullDeck", log.date); break }
            }
        }

        // Marche.
        weekly("walker", weekDays.first { Dayscore.steps(on: $0) >= 10_000 })
        var cumulated = 0
        for day in weekDays {
            cumulated += Dayscore.steps(on: day)
            if cumulated >= 70_000 { weekly("walkWeek", day); break }
        }

        // Repas : 3 repas le même jour, objectif de protéines atteint.
        let weekMeals = input.meals.filter { $0.date >= weekStart }.sorted { $0.date < $1.date }
        var mealsByDay: [Date: [MealLog]] = [:]
        for m in weekMeals { mealsByDay[cal.startOfDay(for: m.date), default: []].append(m) }
        var wellFed: Date?
        var protein: Date?
        for day in mealsByDay.keys.sorted() {
            let list = mealsByDay[day] ?? []
            if wellFed == nil, list.count >= 3 { wellFed = list[2].date }
            if protein == nil {
                var sum = 0
                for m in list {
                    sum += m.protein
                    if sum >= input.goalProtein { protein = m.date; break }
                }
            }
        }
        weekly("wellFed", wellFed)
        weekly("protein", protein)

        // Sommeil (dernière nuit lue dans Apple Santé).
        if let sleep = input.lastNightSleep, sleep >= 7.5 { weekly("goodNight", cal.startOfDay(for: .now)) }

        // Plus lourd : charge max d'un exercice supérieure à celle de sa séance précédente.
        weekly("heavier", heavierDate(input.setLogs, since: weekStart))

        // Plus rapide : séance de muscu plus courte que la précédente de la même carte, sans moins de séries.
        let muscu = input.logs.filter { $0.volume > 0 }.sorted { $0.date < $1.date }
        var faster: Date?
        for (i, log) in muscu.enumerated() where log.date >= weekStart {
            guard let prev = muscu[..<i].last(where: { $0.cardKey == log.cardKey }) else { continue }
            if prev.setsDone > 0, log.setsDone >= prev.setsDone, log.durationSeconds < prev.durationSeconds {
                faster = log.date
                break
            }
        }
        weekly("faster", faster)

        // Constance : 70 ou plus chaque jour de la semaine (vérifiable le dernier jour).
        let fullWeek = Week.days()
        if let last = fullWeek.last, cal.isDateInToday(last) {
            let ok = fullWeek.allSatisfy { Dayscore.parts(on: $0, logs: input.logs, meals: input.meals).total >= 70 }
            if ok { weekly("consistency", .now) }
        }

        // Exploits.
        let history = Dayscore.daily(logs: input.logs, meals: input.meals, days: 120)
        if let over = history.first(where: { $0.value > 100 }) {
            out.append(Unlock(achievementID: "beyond100", tier: 0, week: nil, date: cal.isDateInToday(over.date) ? .now : over.date))
        }
        if let w = input.latestWeight, input.goalWeight > 0, abs(w - input.goalWeight) <= 0.5 {
            out.append(Unlock(achievementID: "goalWeight", tier: 0, week: nil, date: .now))
        }

        // Paliers.
        for a in Achievements.all where a.kind == .tiered {
            let value = progress(of: a.id, input)
            for (tier, threshold) in a.thresholds.enumerated() where value >= threshold {
                out.append(Unlock(achievementID: a.id, tier: tier, week: nil, date: .now))
            }
        }
        return out
    }

    /// Date de la première séance de la semaine où un exercice a été fait plus lourd que la fois précédente.
    private static func heavierDate(_ setLogs: [SetLog], since start: Date) -> Date? {
        var best: Date?
        let byExercise = Dictionary(grouping: setLogs) { Progression.key($0.exercise) }
        for (_, sets) in byExercise {
            let sessions = Dictionary(grouping: sets, by: \.date)
            let dates = sessions.keys.sorted()
            guard dates.count >= 2 else { continue }
            for i in 1..<dates.count where dates[i] >= start {
                let now = sessions[dates[i]]?.map(\.kg).max() ?? 0
                let before = sessions[dates[i - 1]]?.map(\.kg).max() ?? 0
                if before > 0, now > before {
                    if best == nil || dates[i] < best! { best = dates[i] }
                    break
                }
            }
        }
        return best
    }

    /// Nombre de fois où un record (1RM estimé) a été battu, toutes séances confondues.
    static func recordsCount(_ setLogs: [SetLog]) -> Int {
        var count = 0
        let byExercise = Dictionary(grouping: setLogs) { Progression.key($0.exercise) }
        for (_, sets) in byExercise {
            let sessions = Dictionary(grouping: sets, by: \.date)
            var best: Double?
            for date in sessions.keys.sorted() {
                let top = sessions[date]?.map { Progression.e1RM($0) }.max() ?? 0
                if let b = best, top > b + 0.01 { count += 1 }
                best = max(best ?? 0, top)
            }
        }
        return count
    }

    /// Plus longue série de jours consécutifs avec une séance.
    static func bestStreak(_ logs: [SessionLog]) -> Int {
        let cal = Calendar.current
        let days = Set(logs.map { cal.startOfDay(for: $0.date) }).union(Dayscore.extraActiveDays).sorted()
        var best = 0
        var run = 0
        var previous: Date?
        for d in days {
            if let p = previous, let next = cal.date(byAdding: .day, value: 1, to: p), cal.isDate(next, inSameDayAs: d) {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = d
        }
        return best
    }

    private static func restSeconds(_ input: AchievementInput) -> Int {
        let restKeys = Set(input.cards.filter(\.isRest).map(\.key))
        return input.logs.filter { restKeys.contains($0.cardKey) }.reduce(0) { $0 + $1.durationSeconds }
    }

    private static func bestDayscore(_ input: AchievementInput) -> Int {
        Dayscore.daily(logs: input.logs, meals: input.meals, days: 120).map(\.value).max() ?? 0
    }

    /// Plus longue suite de semaines où toutes les cartes du deck ont été jouées.
    private static func bestCompleteWeeksRun(_ input: AchievementInput) -> Int {
        guard !input.cards.isEmpty else { return 0 }
        let all = Set(input.cards.map(\.key))
        var played: [Date: Set<String>] = [:]
        for log in input.logs { played[Week.start(log.date), default: []].insert(log.cardKey) }
        let complete = played.filter { all.isSubset(of: $0.value) }.keys.sorted()
        var best = 0
        var run = 0
        var previous: Date?
        for w in complete {
            if let p = previous, let next = Week.calendar.date(byAdding: .day, value: 7, to: p),
               Week.calendar.isDate(next, inSameDayAs: w) {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = w
        }
        return best
    }
}
