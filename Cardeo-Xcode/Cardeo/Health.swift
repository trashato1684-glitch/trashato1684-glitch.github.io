import Foundation
import HealthKit
import Observation

/// Une séance enregistrée par l'Apple Watch (ou une autre appli) dans Apple Santé.
struct WorkoutSummary: Identifiable {
    let id: UUID
    let name: String
    let symbol: String
    let minutes: Int
    let date: Date
}

/// Ce qu'on lit dans Apple Santé pour la journée.
struct HealthSnapshot {
    var steps: Int?
    /// Sommeil de la dernière nuit, en heures.
    var sleepHours: Double?
    var restingHR: Double?
    /// Moyenne sur 30 jours.
    var restingHRBaseline: Double?
    /// VFC (SDNN) en millisecondes.
    var hrv: Double?
    var hrvBaseline: Double?
    var weights: [(date: Date, kg: Double)] = []
    var workoutsToday: [WorkoutSummary] = []
    var workoutDays: Set<Date> = []

    var hasAnyData: Bool {
        steps != nil || sleepHours != nil || restingHR != nil || hrv != nil || !weights.isEmpty || !workoutDays.isEmpty
    }

    /// Récupération sur 100 : sommeil, VFC et fréquence cardiaque au repos comparées à ta moyenne.
    var recovery: Int? {
        func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
        var parts: [(value: Double, weight: Double)] = []
        if let h = sleepHours { parts.append((clamp(h / 8), 0.4)) }
        if let v = hrv, let b = hrvBaseline, b > 0 { parts.append((clamp(0.55 + (v / b - 1) * 1.5), 0.35)) }
        if let r = restingHR, let b = restingHRBaseline, b > 0 { parts.append((clamp(0.55 - (r / b - 1) * 3), 0.25)) }
        guard !parts.isEmpty else { return nil }
        let weight = parts.reduce(0) { $0 + $1.weight }
        return Int((parts.reduce(0) { $0 + $1.value * $1.weight } / weight * 100).rounded())
    }

    /// Points de Dayscore gagnés grâce aux pas du jour (objectif de pas atteint = +20).
    static var stepsPerPoint: Int { Dayscore.stepsPerPoint }
    static var maxStepPoints: Int { Dayscore.stepsMax }
    static func stepPoints(_ steps: Int) -> Int { Dayscore.stepPoints(steps) }

    /// Bonus et malus santé du Dayscore d'aujourd'hui.
    var factors: [ScoreFactor] {
        var out: [ScoreFactor] = []
        if let h = sleepHours {
            let p = h >= 7.5 ? 3 : (h >= 6.5 ? 0 : -min(6, Int(((6.5 - h) * 4).rounded())))
            out.append(ScoreFactor(label: "Sommeil", points: p, symbol: "bed.double.fill"))
        }
        if let steps {
            // Chaque pas compte, jusqu'à +20 quand l'objectif est atteint. Jamais de malus.
            out.append(ScoreFactor(label: "Pas", points: Self.stepPoints(steps), symbol: "figure.walk"))
        }
        if let v = hrv, let b = hrvBaseline, b > 0 {
            let ratio = v / b
            out.append(ScoreFactor(label: "VFC", points: ratio >= 1.05 ? 2 : (ratio <= 0.9 ? -3 : 0), symbol: "waveform.path.ecg"))
        }
        if let r = restingHR, let b = restingHRBaseline, b > 0 {
            out.append(ScoreFactor(label: "FC au repos", points: r / b >= 1.07 ? -2 : 0, symbol: "heart.fill"))
        }
        return out
    }
}

/// Lecture d'Apple Santé (rien n'est écrit dedans).
@MainActor
@Observable
final class Health {
    static let shared = Health()

    private(set) var snapshot: HealthSnapshot?
    private(set) var isLoading = false
    /// L'utilisateur a déjà connecté Apple Santé (Apple ne dit pas quelles données sont autorisées).
    private(set) var connected: Bool

    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private var lastRefresh: Date?
    private static let connectedKey = "healthConnected"

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private init() {
        connected = UserDefaults.standard.bool(forKey: Self.connectedKey)
    }

    private var readTypes: Set<HKObjectType> {
        [
            HKQuantityType(.stepCount),
            HKQuantityType(.restingHeartRate),
            HKQuantityType(.heartRateVariabilitySDNN),
            HKQuantityType(.bodyMass),
            HKCategoryType(.sleepAnalysis),
            HKObjectType.workoutType()
        ]
    }

    /// Affiche la fenêtre d'autorisation d'Apple Santé, puis lit les données.
    func connect() async {
        guard isAvailable else { return }
        do {
            try await store.requestAuthorization(toShare: [], read: readTypes)
            connected = true
            UserDefaults.standard.set(true, forKey: Self.connectedKey)
            await refresh(force: true)
        } catch {
            connected = false
        }
    }

    /// Relit Apple Santé (au plus une fois par minute, sauf `force`).
    func refresh(force: Bool = false) async {
        guard connected, isAvailable, !isLoading else { return }
        if !force, let last = lastRefresh, Date.now.timeIntervalSince(last) < 60 { return }
        isLoading = true
        defer { isLoading = false }
        lastRefresh = .now

        let cal = Calendar.current
        let now = Date.now
        let today = cal.startOfDay(for: now)
        let monthAgo = cal.date(byAdding: .day, value: -30, to: today) ?? today
        let bpm = HKUnit.count().unitDivided(by: .minute())
        let ms = HKUnit.secondUnit(with: .milli)

        var s = HealthSnapshot()
        if let steps = await sum(.stepCount, unit: .count(), from: today, to: now) {
            s.steps = Int(steps)
        }
        s.restingHR = await latest(.restingHeartRate, unit: bpm, since: cal.date(byAdding: .day, value: -2, to: now) ?? today)
        s.restingHRBaseline = await average(.restingHeartRate, unit: bpm, from: monthAgo, to: today)
        s.hrv = await latest(.heartRateVariabilitySDNN, unit: ms, since: cal.date(byAdding: .day, value: -2, to: now) ?? today)
        s.hrvBaseline = await average(.heartRateVariabilitySDNN, unit: ms, from: monthAgo, to: today)
        s.sleepHours = await lastNightSleep(today: today, now: now)
        s.weights = await weights(since: cal.date(byAdding: .year, value: -5, to: today) ?? today)
        let workouts = await workouts(since: cal.date(byAdding: .day, value: -120, to: today) ?? today)
        s.workoutDays = Set(workouts.map { cal.startOfDay(for: $0.date) })
        s.workoutsToday = workouts.filter { cal.isDateInToday($0.date) }

        // Pas des 7 derniers jours (pour la note de chaque jour, les succès de marche et le cumul).
        var stepsByDay: [Date: Int] = [today: s.steps ?? 0]
        for offset in 1...6 {
            guard let day = cal.date(byAdding: .day, value: -offset, to: today),
                  let next = cal.date(byAdding: .day, value: 1, to: day),
                  let count = await sum(.stepCount, unit: .count(), from: day, to: next) else { continue }
            stepsByDay[day] = Int(count)
        }
        // Le Dayscore (appli et widgets) tient compte des pas et des séances de la montre.
        Dayscore.storeHealth(activeDays: s.workoutDays, steps: stepsByDay)
        snapshot = s
    }

    // MARK: Requêtes

    private func sum(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, to: Date) async -> Double? {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let query = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(id), predicate: predicate),
            options: .cumulativeSum)
        let stats = try? await query.result(for: store)
        return stats?.sumQuantity()?.doubleValue(for: unit)
    }

    private func average(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, to: Date) async -> Double? {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let query = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(id), predicate: predicate),
            options: .discreteAverage)
        let stats = try? await query.result(for: store)
        return stats?.averageQuantity()?.doubleValue(for: unit)
    }

    private func latest(_ id: HKQuantityTypeIdentifier, unit: HKUnit, since: Date) async -> Double? {
        let predicate = HKQuery.predicateForSamples(withStart: since, end: .now)
        let query = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(id), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1)
        let samples = try? await query.result(for: store)
        return samples?.first?.quantity.doubleValue(for: unit)
    }

    /// Sommeil entre 18 h la veille et 14 h (ou maintenant). Les plages qui se chevauchent
    /// (iPhone + montre) ne sont comptées qu'une fois.
    private func lastNightSleep(today: Date, now: Date) async -> Double? {
        let cal = Calendar.current
        let from = cal.date(byAdding: .hour, value: -6, to: today) ?? today
        let to = min(now, cal.date(byAdding: .hour, value: 14, to: today) ?? now)
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let query = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)])
        guard let samples = try? await query.result(for: store) else { return nil }
        let asleep = HKCategoryValueSleepAnalysis.allAsleepValues
        let ranges = samples
            .filter { sample in HKCategoryValueSleepAnalysis(rawValue: sample.value).map { asleep.contains($0) } ?? false }
            .map { (start: $0.startDate, end: $0.endDate) }
            .sorted { $0.start < $1.start }
        var total: TimeInterval = 0
        var current: (start: Date, end: Date)?
        for r in ranges {
            if let c = current, r.start <= c.end {
                current = (c.start, max(c.end, r.end))
            } else {
                if let c = current { total += c.end.timeIntervalSince(c.start) }
                current = r
            }
        }
        if let c = current { total += c.end.timeIntervalSince(c.start) }
        return total > 0 ? total / 3600 : nil
    }

    private func weights(since: Date) async -> [(date: Date, kg: Double)] {
        let predicate = HKQuery.predicateForSamples(withStart: since, end: .now)
        let query = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.bodyMass), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)])
        let samples = (try? await query.result(for: store)) ?? []
        let kg = HKUnit.gramUnit(with: .kilo)
        return samples.map { (date: $0.startDate, kg: $0.quantity.doubleValue(for: kg)) }
    }

    private func workouts(since: Date) async -> [WorkoutSummary] {
        let predicate = HKQuery.predicateForSamples(withStart: since, end: .now)
        let query = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)])
        let samples = (try? await query.result(for: store)) ?? []
        return samples.map { w in
            let d = Self.describe(w.workoutActivityType)
            return WorkoutSummary(id: w.uuid, name: d.name, symbol: d.symbol,
                                  minutes: Int(w.duration / 60), date: w.startDate)
        }
    }

    static func describe(_ type: HKWorkoutActivityType) -> (name: String, symbol: String) {
        switch type {
        case .running: return ("Course", "figure.run")
        case .walking: return ("Marche", "figure.walk")
        case .cycling: return ("Vélo", "figure.outdoor.cycle")
        case .swimming: return ("Natation", "figure.pool.swim")
        case .highIntensityIntervalTraining: return ("HIIT", "bolt.heart")
        case .traditionalStrengthTraining, .functionalStrengthTraining: return ("Musculation", "dumbbell")
        case .yoga: return ("Yoga", "figure.yoga")
        case .hiking: return ("Randonnée", "figure.hiking")
        case .rowing: return ("Rameur", "figure.rower")
        case .elliptical: return ("Elliptique", "figure.elliptical")
        case .mindAndBody: return ("Méditation", "brain.head.profile")
        default: return ("Séance", "figure.mixed.cardio")
        }
    }
}
