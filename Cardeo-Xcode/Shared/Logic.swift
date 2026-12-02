import Foundation

// MARK: - Semaine

enum Week {
    static var calendar: Calendar {
        var c = Calendar(identifier: .iso8601)
        c.locale = Theme.fr
        c.timeZone = .current
        return c
    }

    /// Identifiant de la semaine (le deck se réinitialise quand il change).
    static func id(_ date: Date = .now) -> String {
        let c = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return "\(c.yearForWeekOfYear ?? 0)-\(c.weekOfYear ?? 0)"
    }

    static func start(_ date: Date = .now) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    static func days(_ date: Date = .now) -> [Date] {
        (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start(date)) }
    }

    static let letters = ["L", "M", "M", "J", "V", "S", "D"]
}

// MARK: - Files des decks

enum Queue {
    static func load(_ raw: String, keys: [String]) -> [String] {
        var q = raw.split(separator: ",").map(String.init).filter { keys.contains($0) }
        for k in keys where !q.contains(k) { q.append(k) }
        return q
    }

    static func sendToBack(_ key: String, in queue: [String]) -> String {
        var q = queue.filter { $0 != key }
        q.append(key)
        return q.joined(separator: ",")
    }

    /// Cartes jouées (ou plats mangés) pendant la période qui n'ont pas encore été rangées au fond de la file.
    static func fresh(done: [String: Date], settledRaw: String, period: String) -> Set<String> {
        let prefix = period + "|"
        let settled: Set<String> = settledRaw.hasPrefix(prefix)
            ? Set(settledRaw.dropFirst(prefix.count).split(separator: ",").map(String.init))
            : []
        return Set(done.keys).subtracting(settled)
    }

    /// Range une seule fois au fond de la file chaque carte qui vient d'être jouée (ou mangée),
    /// puis fait tourner la file pour remettre une carte colorée devant.
    /// `settledRaw` = « période|clé1,clé2 » : les cartes déjà rangées pendant la période.
    /// Renvoie nil s'il n'y a rien à changer.
    static func settle(queue: [String], done: [String: Date], settledRaw: String,
                       period: String) -> (queue: String, settled: String)? {
        let prefix = period + "|"
        var settled: Set<String> = settledRaw.hasPrefix(prefix)
            ? Set(settledRaw.dropFirst(prefix.count).split(separator: ",").map(String.init))
            : []
        let fresh = done.filter { !settled.contains($0.key) }
            .sorted { $0.value < $1.value }
            .map(\.key)
        guard !fresh.isEmpty else {
            return settledRaw.hasPrefix(prefix) ? nil : (queue.joined(separator: ","), prefix)
        }
        var q = queue
        for key in fresh {
            q.removeAll { $0 == key }
            q.append(key)
            settled.insert(key)
        }
        if let i = q.firstIndex(where: { done[$0] == nil }), i > 0 {
            q = Array(q[i...] + q[..<i])
        }
        return (q.joined(separator: ","), prefix + settled.sorted().joined(separator: ","))
    }
}

/// État du Training deck pour la semaine en cours.
struct TrainingDeckState {
    let ordered: [Card]
    let playedOn: [String: Date]

    init(cards: [Card], logs: [SessionLog], raw: String, rawWeek: String) {
        let keys = cards.map(\.key)
        let queue = rawWeek == Week.id() ? Queue.load(raw, keys: keys) : keys
        let weekStart = Week.start()
        var played: [String: Date] = [:]
        for log in logs where log.date >= weekStart && played[log.cardKey] == nil {
            played[log.cardKey] = log.date
        }
        let byKey = Dictionary(cards.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let inQueue = queue.compactMap { byKey[$0] }
        // L'ordre suit la file : glisser à gauche fait défiler toutes les cartes, grises comprises.
        ordered = inQueue
        playedOn = played
    }

    var front: Card? { ordered.first { playedOn[$0.key] == nil } }
    var playedCount: Int { playedOn.count }
    var queueKeys: [String] { ordered.map(\.key) }
}

// MARK: - Carte du jour

/// La carte la plus logique du jour, mise une fois par jour en tête du Fitness Deck.
/// On peut toujours glisser pour en choisir une autre : le tri ne se refait que le lendemain.
enum DeckCoach {
    private static let dayKey = "trainingSuggestedDay.v2"

    /// Planning de la semaine (programme PPL Hybride, page Notion « Corps ») : jour → carte.
    /// Jours du calendrier : 1 = dimanche, 2 = lundi… 7 = samedi. Jeudi et dimanche : pas de séance prévue.
    /// Séance prévue déjà jouée (ou jour sans séance) : la logique habituelle prend le relais.
    static let weeklyPlan: [Int: String] = [2: "push", 3: "pull", 4: "legs", 6: "upper", 7: "lower"]

    /// - D'abord la séance prévue ce jour-là dans le planning de la semaine.
    /// - Après deux grosses séances sur deux jours rapprochés : une carte de récupération (Mind).
    /// - Sinon : la carte qui suit la dernière jouée dans l'ordre du deck (après Push, Pull ; après Pull, Legs…),
    ///   en sautant celles déjà jouées cette semaine et les cartes de récupération.
    static func suggestion(cards: [Card], logs: [SessionLog], playedOn: [String: Date], now: Date = .now) -> Card? {
        let ordered = cards.sorted { $0.position < $1.position }
        let byKey = Dictionary(ordered.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let available = ordered.filter { playedOn[$0.key] == nil }
        guard !available.isEmpty else { return nil }

        // Le planning de la semaine d'abord (page Notion « Corps ») : la séance prévue aujourd'hui.
        let weekday = Calendar.current.component(.weekday, from: now)
        if let plannedKey = weeklyPlan[weekday], let planned = available.first(where: { $0.key == plannedKey }) {
            return planned
        }
        let recent = logs.sorted { $0.date > $1.date }
        func isEffort(_ log: SessionLog) -> Bool { byKey[log.cardKey].map { !$0.isRest } ?? false }

        let cal = Calendar.current
        let lastTwo = Array(recent.prefix(2))
        if lastTwo.count == 2, lastTwo.allSatisfy(isEffort),
           let days = cal.dateComponents([.day], from: cal.startOfDay(for: lastTwo[1].date),
                                         to: cal.startOfDay(for: now)).day, days <= 2,
           let recovery = available.first(where: { $0.isRest }) {
            return recovery
        }
        if let last = recent.first(where: isEffort),
           let i = ordered.firstIndex(where: { $0.key == last.cardKey }) {
            for step in 1...ordered.count {
                let card = ordered[(i + step) % ordered.count]
                if !card.isRest && playedOn[card.key] == nil { return card }
            }
        }
        return available.first { !$0.isRest } ?? available.first
    }

    /// Une fois par jour : la carte suggérée passe en tête de la file du Fitness Deck
    /// (lue aussi par l'Accueil et les widgets).
    static func applyDaily(cards: [Card], logs: [SessionLog]) {
        let defaults = UserDefaults.cardeo
        let c = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        let today = "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
        guard !cards.isEmpty, defaults.string(forKey: dayKey) != today else { return }
        let state = TrainingDeckState(cards: cards, logs: logs,
                                      raw: defaults.string(forKey: "trainingQueue") ?? "",
                                      rawWeek: defaults.string(forKey: "trainingQueueWeek") ?? "")
        defaults.set(today, forKey: dayKey)
        guard let pick = suggestion(cards: cards, logs: logs, playedOn: state.playedOn),
              state.queueKeys.first != pick.key else { return }
        var queue = state.queueKeys.filter { $0 != pick.key }
        queue.insert(pick.key, at: 0)
        defaults.set(queue.joined(separator: ","), forKey: "trainingQueue")
        defaults.set(Week.id(), forKey: "trainingQueueWeek")
    }
}

// MARK: - Score de séance

struct ScorePart: Identifiable {
    let label: String
    let max: Int
    let ratio: Double
    /// Ce qui explique la note, en une phrase (« +3 % vs la dernière fois »).
    var detail: String = ""
    var symbol: String = "circle"
    var id: String { label }
    var points: Int { Int((Double(max) * ratio).rounded()) }
}

/// Note d'une séance sur 100, en trois parties qui ont du sens :
/// - Séries (40) : ce qui était prévu a-t-il été fait ?
/// - Progression (35) : plus fort que la dernière fois sur les mêmes exercices ?
/// - Rythme (25) : durée proche de l'objectif, repos respectés.
enum Scoring {
    static func reps(_ text: String) -> Double {
        let digits = text.prefix { $0.isNumber }
        return Double(digits) ?? 0
    }

    /// - progress : évolution moyenne du 1RM estimé par rapport à la dernière séance de chaque exercice
    ///   (+0,03 = +3 %) ; nil si aucun exercice n'a d'historique.
    static func parts(setsDone: Int, setsTotal: Int, progress: Double?, records: Int,
                      seconds: Int, targetMinutes: Int, rests: Int, shortRests: Int) -> [ScorePart] {
        // Séries.
        let pSets = setsTotal > 0 ? Double(setsDone) / Double(setsTotal) : 0
        let missed = max(0, setsTotal - setsDone)
        let setsDetail = missed == 0 ? "\(setsDone)/\(setsTotal) séries validées : programme complet"
                                     : "\(setsDone)/\(setsTotal) séries validées · \(missed) manquée\(missed > 1 ? "s" : "")"

        // Progression : au-delà de +2,5 % c'est le maximum ; tenir son niveau vaut les trois quarts.
        let pProgress: Double
        var progressDetail: String
        if let p = progress {
            pProgress = p >= 0 ? min(1, 0.75 + 10 * p) : max(0, 0.75 + 5 * p)
            let pct = Int((p * 100).rounded())
            progressDetail = pct == 0 ? "Même niveau que la dernière fois"
                : "\(pct > 0 ? "+" : "−")\(abs(pct)) % de force vs la dernière fois"
        } else {
            pProgress = pSets
            progressDetail = "Première fois : ta référence est posée"
        }
        if records > 0 { progressDetail += " · \(records) record\(records > 1 ? "s" : "")" }

        // Rythme : la durée compte pleinement entre 50 % et 120 % de l'objectif.
        let target = Double(max(1, targetMinutes) * 60)
        let s = Double(seconds)
        let pTime: Double = s < 0.5 * target ? s / (0.5 * target)
            : (s <= 1.2 * target ? 1 : max(0, 1 - (s - 1.2 * target) / target))
        let pRest = rests > 0 ? max(0, 1 - Double(shortRests) / Double(rests)) : 1
        let minutes = max(1, seconds / 60)
        let restDetail = shortRests == 0 ? "repos respectés"
            : "\(shortRests) repos écourté\(shortRests > 1 ? "s" : "")"

        return [
            ScorePart(label: "Séries", max: 40, ratio: pSets, detail: setsDetail, symbol: "checkmark.circle"),
            ScorePart(label: "Progression", max: 35, ratio: pProgress, detail: progressDetail, symbol: "chart.line.uptrend.xyaxis"),
            ScorePart(label: "Rythme", max: 25, ratio: 0.5 * pTime + 0.5 * pRest,
                      detail: "\(minutes) min pour \(targetMinutes) prévues · \(restDetail)", symbol: "metronome")
        ]
    }

    static func verdict(_ total: Int) -> String {
        switch total {
        case 85...: return "Séance exceptionnelle"
        case 70..<85: return "Très bonne séance"
        case 50..<70: return "Séance correcte"
        default: return "Séance incomplète"
        }
    }
}

// MARK: - Dayscore

/// Une raison pour laquelle le Dayscore bouge aujourd'hui (« +4 Régularité », « −2 Sommeil »…).
struct ScoreFactor: Identifiable {
    let label: String
    let points: Int
    let symbol: String
    var id: String { label }
}

struct DayPoint: Identifiable {
    let date: Date
    let value: Int
    var id: Date { date }
}

/// Note du jour, pensée comme une journée réussie :
/// - séance bien faite : jusqu'à 50 pts (score de la séance ÷ 2) ;
/// - bien manger : jusqu'à 30 pts (calories proches de l'objectif + protéines atteintes) ;
///   → une bonne séance et une journée bien nourrie ≈ 80 ;
/// - les pas : jusqu'à 20 pts (objectif de pas atteint = +20) → une journée complète = 100 ;
/// - les succès débloqués dans la journée ajoutent des points bonus : on peut dépasser 100.
/// Chaque journée est notée pour elle-même : la note varie d'un jour à l'autre.
enum Dayscore {
    static let sessionMax = 50
    static let foodMax = 30
    static let stepsMax = 20

    struct Parts {
        var session = 0
        var food = 0
        var steps = 0
        var bonus = 0
        var total: Int { session + food + steps + bonus }
        /// Points encore à gagner aujourd'hui (hors bonus).
        var sessionLeft: Int { max(0, Dayscore.sessionMax - session) }
        var foodLeft: Int { max(0, Dayscore.foodMax - food) }
        var stepsLeft: Int { max(0, Dayscore.stepsMax - steps) }
        var left: Int { sessionLeft + foodLeft + stepsLeft }
    }

    /// Détail de la note d'une journée.
    static func parts(on day: Date, logs: [SessionLog], meals: [MealLog]) -> Parts {
        let cal = Calendar.current
        let d = cal.startOfDay(for: day)
        var p = Parts()
        if let best = logs.filter({ cal.isDate($0.date, inSameDayAs: d) }).map(\.score).max() {
            p.session = Int((Double(min(100, max(0, best))) * Double(sessionMax) / 100).rounded())
        } else if extraActiveDays.contains(d) {
            // Séance Apple Watch seule : comptée comme une séance correcte.
            p.session = Int((Double(watchSessionScore) * Double(sessionMax) / 100).rounded())
        }
        let dayMeals = meals.filter { cal.isDate($0.date, inSameDayAs: d) }
        p.food = foodPoints(kcal: dayMeals.reduce(0) { $0 + $1.kcal },
                            protein: dayMeals.reduce(0) { $0 + $1.protein },
                            hasMeals: !dayMeals.isEmpty)
        p.steps = stepPoints(steps(on: d))
        p.bonus = achievementBonus(on: d)
        return p
    }

    /// Calories : 15 pts à ±10 % de l'objectif, 10 à ±20 %, 5 à ±30 %. Protéines : jusqu'à 15 pts.
    static func foodPoints(kcal: Int, protein: Int, hasMeals: Bool) -> Int {
        guard hasMeals else { return 0 }
        let g = goals
        let gap = abs(1 - Double(kcal) / Double(max(1, g.kcal)))
        let kcalPoints = gap <= 0.1 ? 15 : (gap <= 0.2 ? 10 : (gap <= 0.3 ? 5 : 0))
        let proteinPoints = Int((min(1, Double(protein) / Double(max(1, g.protein))) * 15).rounded())
        return kcalPoints + proteinPoints
    }

    /// Points rapportés par les pas : proportionnels à l'objectif, 20 pts quand il est atteint.
    static func stepPoints(_ steps: Int) -> Int {
        min(stepsMax, max(0, steps) * stepsMax / max(1, goals.steps))
    }

    /// Nombre de pas pour gagner un point.
    static var stepsPerPoint: Int { max(1, goals.steps / stepsMax) }

    static func daily(logs: [SessionLog], meals: [MealLog] = [], days: Int, until: Date = .now) -> [DayPoint] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: until)
        guard days > 0, let first = cal.date(byAdding: .day, value: -(days - 1), to: today) else { return [] }
        // Un seul passage sur les séances et les repas (et une seule lecture des pas et des bonus),
        // au lieu d'un passage complet par jour : même résultat, bien plus rapide sur 120 jours.
        let all = scores(from: first, until: today, logs: logs, meals: meals)
        return (0..<days).reversed().compactMap { offset in
            guard let d = cal.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return DayPoint(date: d, value: all[d] ?? 0)
        }
    }

    /// Moyenne par semaine sur les `weeks` dernières semaines.
    static func weekly(logs: [SessionLog], meals: [MealLog] = [], weeks: Int) -> [DayPoint] {
        let points = daily(logs: logs, meals: meals, days: weeks * 7)
        return stride(from: 0, to: points.count, by: 7).map { i in
            let chunk = points[i..<min(i + 7, points.count)]
            let avg = chunk.map(\.value).reduce(0, +) / max(1, chunk.count)
            return DayPoint(date: chunk.first!.date, value: avg)
        }
    }

    /// Note de chaque jour entre `from` et `until` (inclus), calculée en un seul passage
    /// (pour les graphiques sur plusieurs mois ou années).
    static func scores(from: Date, until: Date = .now, logs: [SessionLog], meals: [MealLog]) -> [Date: Int] {
        let cal = Calendar.current
        let start = cal.startOfDay(for: from)
        let end = cal.startOfDay(for: until)
        guard start <= end else { return [:] }
        var best: [Date: Int] = [:]
        for l in logs where l.date >= start {
            let d = cal.startOfDay(for: l.date)
            best[d] = max(best[d] ?? Int.min, l.score)
        }
        var food: [Date: (kcal: Int, protein: Int)] = [:]
        for m in meals where m.date >= start {
            let d = cal.startOfDay(for: m.date)
            let f = food[d] ?? (0, 0)
            food[d] = (f.kcal + m.kcal, f.protein + m.protein)
        }
        let steps = stepsByDay
        let bonus = UserDefaults.cardeo.dictionary(forKey: bonusKey) as? [String: Int] ?? [:]
        let active = extraActiveDays
        var out: [Date: Int] = [:]
        var d = start
        while d <= end {
            var p = Parts()
            if let b = best[d] {
                p.session = Int((Double(min(100, max(0, b))) * Double(sessionMax) / 100).rounded())
            } else if active.contains(d) {
                p.session = Int((Double(watchSessionScore) * Double(sessionMax) / 100).rounded())
            }
            if let f = food[d] { p.food = foodPoints(kcal: f.kcal, protein: f.protein, hasMeals: true) }
            let id = dayID(d)
            p.steps = stepPoints(steps[id] ?? 0)
            p.bonus = bonus[id] ?? 0
            out[d] = p.total
            guard let next = cal.date(byAdding: .day, value: 1, to: d) else { break }
            d = next
        }
        return out
    }

    /// Nombre de jours consécutifs avec une séance validée (aujourd'hui compris s'il y en a une).
    static func streak(logs: [SessionLog], until: Date = .now) -> Int {
        let cal = Calendar.current
        let days = Set(logs.map { cal.startOfDay(for: $0.date) }).union(extraActiveDays)
        var day = cal.startOfDay(for: until)
        if !days.contains(day) { day = cal.date(byAdding: .day, value: -1, to: day) ?? day }
        var n = 0
        while days.contains(day) {
            n += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return n
    }

    /// Ce qui compose la note d'aujourd'hui.
    static func breakdown(logs: [SessionLog], meals: [MealLog]) -> [ScoreFactor] {
        let p = parts(on: .now, logs: logs, meals: meals)
        var out = [
            ScoreFactor(label: "Séance", points: p.session, symbol: "dumbbell.fill"),
            ScoreFactor(label: "Alimentation", points: p.food, symbol: "fork.knife"),
            ScoreFactor(label: "Pas", points: p.steps, symbol: "figure.walk")
        ]
        if p.bonus > 0 {
            out.append(ScoreFactor(label: "Succès & Joker", points: p.bonus, symbol: "sparkles"))
        }
        return out
    }
}

extension Dayscore {
    /// Note donnée à un jour où la seule activité est une séance enregistrée par l'Apple Watch.
    static let watchSessionScore = 60

    private static let activeDaysKey = "watchWorkoutDays"
    private static let stepsKey = "stepsByDay"
    private static let bonusKey = "achievementBonusByDay"

    static func dayID(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    /// Jours avec une séance Apple Watch (début de journée).
    static var extraActiveDays: Set<Date> {
        let raw = UserDefaults.cardeo.string(forKey: activeDaysKey) ?? ""
        let cal = Calendar.current
        return Set(raw.split(separator: ",").compactMap { Double($0) }.map {
            cal.startOfDay(for: Date(timeIntervalSince1970: $0))
        })
    }

    /// Enregistré par l'appli après lecture d'Apple Santé (lu aussi par les widgets).
    static func storeHealth(activeDays: Set<Date>, steps: [Date: Int]) {
        let d = UserDefaults.cardeo
        d.set(activeDays.map { String(Int($0.timeIntervalSince1970)) }.joined(separator: ","), forKey: activeDaysKey)
        var all = stepsByDay
        for (day, count) in steps { all[dayID(day)] = count }
        d.set(all, forKey: stepsKey)
    }

    /// Pas par jour (clé = `dayID`), gardés au fil des lectures d'Apple Santé.
    static var stepsByDay: [String: Int] {
        UserDefaults.cardeo.dictionary(forKey: stepsKey) as? [String: Int] ?? [:]
    }

    static func steps(on day: Date) -> Int { stepsByDay[dayID(day)] ?? 0 }

    /// Points bonus gagnés par les succès débloqués ce jour-là.
    static func achievementBonus(on day: Date) -> Int {
        (UserDefaults.cardeo.dictionary(forKey: bonusKey) as? [String: Int])?[dayID(day)] ?? 0
    }

    /// Efface les points bonus (succès & Joker) de tous les jours.
    static func resetBonus() {
        UserDefaults.cardeo.removeObject(forKey: bonusKey)
    }

    static func addAchievementBonus(_ points: Int, on day: Date) {
        guard points > 0 else { return }
        var all = UserDefaults.cardeo.dictionary(forKey: bonusKey) as? [String: Int] ?? [:]
        all[dayID(day), default: 0] += points
        UserDefaults.cardeo.set(all, forKey: bonusKey)
    }

    /// Objectifs (réglés dans l'appli, recopiés ici pour que les widgets les connaissent aussi).
    static var goals: (kcal: Int, protein: Int, steps: Int) {
        let d = UserDefaults.cardeo
        func value(_ key: String, _ fallback: Int) -> Int {
            let v = d.integer(forKey: key)
            return v > 0 ? v : fallback
        }
        return (value("goalKcal", 2600), value("goalProtein", 160), value("goalSteps", 10_000))
    }

    /// Recopie les objectifs de l'appli dans l'espace partagé avec les widgets.
    static func syncGoals() {
        let app = UserDefaults.standard
        let shared = UserDefaults.cardeo
        guard app !== shared else { return }
        for key in ["goalKcal", "goalProtein", "goalSteps"] where app.object(forKey: key) != nil {
            shared.set(app.integer(forKey: key), forKey: key)
        }
    }
}

// MARK: - Objectif suggéré

/// Un objectif court proposé par l'app, avec une icône simple.
struct CardSuggestion {
    let symbol: String
    let text: String
}

/// Propose chaque jour un objectif différent pour une carte, tiré de son programme.
/// Le choix ne dépend que de la carte et du jour : il est le même partout dans l'app.
enum Suggest {
    static func goal(for card: Card, on date: Date = .now) -> CardSuggestion {
        let options = candidates(for: card)
        let day = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0
        // Hachage stable (hashValue change à chaque lancement).
        let seed = card.key.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return options[(day + seed) % options.count]
    }

    private static func candidates(for card: Card) -> [CardSuggestion] {
        switch card.categoryKind {
        case .focus:
            var list = [
                CardSuggestion(symbol: "bell.slash", text: "Coupe les notifications avant de commencer"),
                CardSuggestion(symbol: "wind", text: "Expire plus longtemps que tu n’inspires"),
                CardSuggestion(symbol: "eye.slash", text: "Garde les yeux fermés jusqu’à la fin"),
                CardSuggestion(symbol: "hand.raised", text: "Reste immobile pendant toute la séance"),
            ]
            if !card.steps.isEmpty {
                list.append(CardSuggestion(symbol: "checkmark.circle", text: "Va au bout des \(card.steps.count) étapes"))
            }
            return list
        case .cardio:
            return [
                CardSuggestion(symbol: "figure.run", text: "Garde un rythme où tu peux encore parler"),
                CardSuggestion(symbol: "plus", text: "Ajoute 5 minutes à ta séance"),
                CardSuggestion(symbol: "bolt", text: "Termine par une minute à fond"),
                CardSuggestion(symbol: "stopwatch", text: "Tiens \(card.targetMinutes) minutes sans t’arrêter"),
                CardSuggestion(symbol: "drop", text: "Bois un grand verre d’eau avant de partir"),
            ]
        case .muscu:
            var list: [CardSuggestion] = []
            let exercises = card.sortedExercises.filter { !$0.sets.isEmpty }
            for exercise in exercises.prefix(4) {
                let heaviest = exercise.sets.map(\.kg).max() ?? 0
                if heaviest > 0 {
                    list.append(CardSuggestion(symbol: "arrow.up",
                                               text: "\(exercise.name) : ajoute 2,5 kg"))
                }
                list.append(CardSuggestion(symbol: "plus",
                                           text: "\(exercise.name) : une rép de plus par série"))
            }
            let totalSets = exercises.reduce(0) { $0 + $1.sets.count }
            if totalSets > 0 {
                list.append(CardSuggestion(symbol: "checkmark.circle", text: "Valide les \(totalSets) séries prévues"))
            }
            list += [
                CardSuggestion(symbol: "stopwatch", text: "Boucle la séance en \(card.targetMinutes) minutes"),
                CardSuggestion(symbol: "timer", text: "Respecte tes repos, pas une seconde de plus"),
                CardSuggestion(symbol: "tortoise", text: "Descends en 3 secondes à chaque répétition"),
            ]
            return list
        }
    }
}
