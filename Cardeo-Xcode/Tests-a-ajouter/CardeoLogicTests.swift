import Testing
import Foundation
import SwiftData
@testable import Cardeo

// Tests du cœur de Cardeo : le calcul du Dayscore et les succès.
// Lancement dans Xcode : Cmd+U (de préférence sur un simulateur).
// Les réglages partagés touchés par les tests (pas, bonus, objectifs) sont sauvegardés puis remis en place.

// MARK: - Outils

@MainActor
enum Fixture {
    /// Base en mémoire : permet de créer des séances et repas sans toucher aux vraies données.
    static let container: ModelContainer = {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try! ModelContainer(for: SharedStore.schema, configurations: [config])
    }()

    static let keys = ["stepsByDay", "achievementBonusByDay", "watchWorkoutDays", "goalKcal", "goalProtein", "goalSteps"]

    static func snapshot() -> [String: Any] {
        var saved: [String: Any] = [:]
        for k in keys { saved[k] = UserDefaults.cardeo.object(forKey: k) }
        return saved
    }

    static func reset() {
        _ = container
        for k in keys { UserDefaults.cardeo.removeObject(forKey: k) }
        UserDefaults.cardeo.set(2600, forKey: "goalKcal")
        UserDefaults.cardeo.set(160, forKey: "goalProtein")
        UserDefaults.cardeo.set(10_000, forKey: "goalSteps")
    }

    static func restore(_ saved: [String: Any]) {
        for k in keys {
            if let v = saved[k] { UserDefaults.cardeo.set(v, forKey: k) } else { UserDefaults.cardeo.removeObject(forKey: k) }
        }
    }

    static func session(_ score: Int, on date: Date, card: String = "push", volume: Double = 5_000,
                        seconds: Int = 3_600, sets: Int = 12) -> SessionLog {
        SessionLog(date: date, cardKey: card, cardName: card.capitalized, volume: volume,
                   durationSeconds: seconds, setsDone: sets, setsTotal: 12, score: score)
    }

    static func meal(kcal: Int, protein: Int, on date: Date) -> MealLog {
        MealLog(date: date, mealKey: "test-\(UUID().uuidString)", name: "Test", kcal: kcal, protein: protein)
    }

    static func set(_ exercise: String, kg: Double, reps: Int = 5, on date: Date) -> SetLog {
        SetLog(date: date, cardKey: "push", exercise: exercise, setIndex: 0, setsPlanned: 3, reps: reps, kg: kg)
    }

    static func steps(_ count: Int, on day: Date) {
        Dayscore.storeHealth(activeDays: [], steps: [day: count])
    }

    /// Un mercredi midi, loin de tes vraies données.
    static let day = DateComponents(calendar: .current, year: 2020, month: 1, day: 8, hour: 12).date!
}

// MARK: - Dayscore

@MainActor
@Suite("Dayscore", .serialized)
struct DayscoreTests {
    let day = Fixture.day

    private func run(_ body: () -> Void) {
        let saved = Fixture.snapshot()
        Fixture.reset()
        body()
        Fixture.restore(saved)
    }

    @Test("Bonne séance + bien manger + 10 000 pas = 100")
    func perfectDay() {
        run {
            Fixture.steps(10_000, on: day)
            let p = Dayscore.parts(on: day, logs: [Fixture.session(100, on: day)],
                                   meals: [Fixture.meal(kcal: 1_300, protein: 80, on: day),
                                           Fixture.meal(kcal: 1_300, protein: 80, on: day)])
            #expect(p.session == 50)
            #expect(p.food == 30)
            #expect(p.steps == 20)
            #expect(p.total == 100)
            #expect(p.left == 0)
        }
    }

    @Test("Bonne séance + bien manger, sans les pas ≈ 80")
    func goodSessionAndFood() {
        run {
            let p = Dayscore.parts(on: day, logs: [Fixture.session(92, on: day)],
                                   meals: [Fixture.meal(kcal: 2_600, protein: 160, on: day)])
            #expect((74...80).contains(p.total))
        }
    }

    @Test("Un succès le même jour fait dépasser 100")
    func bonusAbove100() {
        run {
            Fixture.steps(10_000, on: day)
            Dayscore.addAchievementBonus(5, on: day)
            let p = Dayscore.parts(on: day, logs: [Fixture.session(100, on: day)],
                                   meals: [Fixture.meal(kcal: 2_600, protein: 160, on: day)])
            #expect(p.bonus == 5)
            #expect(p.total == 105)
        }
    }

    @Test("Les pas sont proportionnels à l’objectif, plafonnés à 20")
    func stepsPoints() {
        run {
            #expect(Dayscore.stepPoints(0) == 0)
            #expect(Dayscore.stepPoints(5_000) == 10)
            #expect(Dayscore.stepPoints(10_000) == 20)
            #expect(Dayscore.stepPoints(25_000) == 20)
        }
    }

    @Test("Repas : paliers de calories et protéines")
    func foodPoints() {
        run {
            #expect(Dayscore.foodPoints(kcal: 0, protein: 0, hasMeals: false) == 0)
            #expect(Dayscore.foodPoints(kcal: 2_600, protein: 160, hasMeals: true) == 30)
            #expect(Dayscore.foodPoints(kcal: 3_000, protein: 160, hasMeals: true) == 25)   // +15 % → 10 pts
            #expect(Dayscore.foodPoints(kcal: 1_300, protein: 80, hasMeals: true) == 8)     // −50 % → 0 + moitié des protéines
        }
    }

    @Test("Seule la meilleure séance de la journée compte")
    func bestSessionOfDay() {
        run {
            let p = Dayscore.parts(on: day, logs: [Fixture.session(60, on: day), Fixture.session(90, on: day)], meals: [])
            #expect(p.session == 45)
        }
    }

    @Test("Une séance Apple Watch seule vaut 30 points")
    func watchOnlyDay() {
        run {
            Dayscore.storeHealth(activeDays: [Calendar.current.startOfDay(for: day)], steps: [:])
            let p = Dayscore.parts(on: day, logs: [], meals: [])
            #expect(p.session == 30)
        }
    }

    @Test("Points restants de la journée")
    func pointsLeft() {
        run {
            Fixture.steps(5_000, on: day)
            let p = Dayscore.parts(on: day, logs: [Fixture.session(90, on: day)],
                                   meals: [Fixture.meal(kcal: 2_600, protein: 160, on: day)])
            #expect(p.sessionLeft == 5)
            #expect(p.foodLeft == 0)
            #expect(p.stepsLeft == 10)
            #expect(p.left == 15)
        }
    }
}

// MARK: - Succès

@MainActor
@Suite("Succès", .serialized)
struct AchievementTests {
    private func run(_ body: () -> Void) {
        let saved = Fixture.snapshot()
        Fixture.reset()
        body()
        Fixture.restore(saved)
    }

    private func input(logs: [SessionLog] = [], sets: [SetLog] = [], meals: [MealLog] = []) -> AchievementInput {
        AchievementInput(cards: [], logs: logs, setLogs: sets, meals: meals,
                         latestWeight: nil, goalWeight: 0, goalProtein: 160, lastNightSleep: nil)
    }

    private var lastWeek: Date { Week.start().addingTimeInterval(-2 * 86_400) }

    @Test("Un succès hebdo n’est obtenu qu’une fois par semaine")
    func weeklyOnce() {
        run {
            let found = AchievementCenter.compute(input(logs: [Fixture.session(80, on: .now),
                                                               Fixture.session(85, on: .now.addingTimeInterval(-60))]))
            #expect(found.filter { $0.achievementID == "firstSession" }.count == 1)
        }
    }

    @Test("Aucun succès en double dans un même calcul")
    func noDuplicates() {
        run {
            let logs = (0..<30).map { Fixture.session(95, on: .now.addingTimeInterval(Double(-$0) * 86_400)) }
            let ids = AchievementCenter.compute(input(logs: logs)).map(\.id)
            #expect(Set(ids).count == ids.count)
        }
    }

    @Test("Plus lourd : charge en hausse par rapport à la séance précédente")
    func heavier() {
        run {
            let up = AchievementCenter.compute(input(sets: [Fixture.set("Développé couché", kg: 80, on: lastWeek),
                                                            Fixture.set("Développé couché", kg: 85, on: .now)]))
            #expect(up.contains { $0.achievementID == "heavier" })
            let same = AchievementCenter.compute(input(sets: [Fixture.set("Développé couché", kg: 80, on: lastWeek),
                                                              Fixture.set("Développé couché", kg: 80, on: .now)]))
            #expect(!same.contains { $0.achievementID == "heavier" })
        }
    }

    @Test("Plus rapide : séance plus courte sans moins de séries")
    func faster() {
        run {
            let quicker = AchievementCenter.compute(input(logs: [Fixture.session(80, on: lastWeek, seconds: 3_600),
                                                                 Fixture.session(80, on: .now, seconds: 3_200)]))
            #expect(quicker.contains { $0.achievementID == "faster" })
            let fewerSets = AchievementCenter.compute(input(logs: [Fixture.session(80, on: lastWeek, seconds: 3_600, sets: 12),
                                                                   Fixture.session(80, on: .now, seconds: 3_000, sets: 8)]))
            #expect(!fewerSets.contains { $0.achievementID == "faster" })
        }
    }

    @Test("Records battus comptés séance par séance")
    func records() {
        let base = Date.now.addingTimeInterval(-30 * 86_400)
        let sets = [Fixture.set("Squat", kg: 100, on: base),
                    Fixture.set("Squat", kg: 105, on: base.addingTimeInterval(86_400)),
                    Fixture.set("Squat", kg: 105, on: base.addingTimeInterval(2 * 86_400)),
                    Fixture.set("Squat", kg: 110, on: base.addingTimeInterval(3 * 86_400))]
        #expect(AchievementCenter.recordsCount(sets) == 2)
    }

    @Test("Plus longue série de jours consécutifs")
    func streak() {
        run {
            let d = Date.now.addingTimeInterval(-10 * 86_400)
            let logs = [0, 1, 2, 5].map { Fixture.session(70, on: d.addingTimeInterval(Double($0) * 86_400)) }
            #expect(AchievementCenter.bestStreak(logs) == 3)
        }
    }

    @Test("Paliers : 25 séances = bronze seulement")
    func tiers() {
        run {
            let logs = (0..<25).map { Fixture.session(70, on: .now.addingTimeInterval(Double(-$0 - 40) * 86_400)) }
            let found = AchievementCenter.compute(input(logs: logs)).filter { $0.achievementID == "sessions" }
            #expect(found.map(\.tier) == [0])
        }
    }

    @Test("Au-delà de 100 : une journée au-dessus de 100")
    func beyond100() {
        run {
            let d = Calendar.current.startOfDay(for: .now.addingTimeInterval(-2 * 86_400)).addingTimeInterval(12 * 3600)
            Fixture.steps(10_000, on: d)
            Dayscore.addAchievementBonus(5, on: d)
            let found = AchievementCenter.compute(input(logs: [Fixture.session(100, on: d)],
                                                        meals: [Fixture.meal(kcal: 2_600, protein: 160, on: d)]))
            #expect(found.contains { $0.achievementID == "beyond100" })
        }
    }
}
