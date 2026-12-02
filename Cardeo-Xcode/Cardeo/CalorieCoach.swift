import SwiftUI
import SwiftData

/// Objectif de calories qui suit la courbe de poids.
/// Prise de masse : viser +0,25 à +0,5 kg par semaine. Perte : −0,25 à −0,75 kg par semaine.
/// Si la tendance des 3 dernières semaines sort de la fourchette, Cardeo propose d'ajuster l'objectif.
/// Une proposition au plus toutes les 2 semaines, le temps que le corps réagisse au réglage précédent.
enum CalorieCoach {
    struct Advice: Equatable {
        let delta: Int
        let text: String
    }

    private static let lastChangeKey = "calorieCoachLastChange"
    private static let dismissedKey = "calorieCoachDismissed"
    private static let pause: TimeInterval = 14 * 86_400

    @MainActor
    static func advice(weights: [WeightPoint], goalWeight: Double, goalKcal: Int) -> Advice? {
        guard goalWeight > 0, let current = weights.last?.kg else { return nil }
        let d = UserDefaults.standard
        let lastChange = d.double(forKey: lastChangeKey)
        let dismissed = d.double(forKey: dismissedKey)
        let now = Date.now.timeIntervalSince1970
        guard now - max(lastChange, dismissed) > pause else { return nil }

        // Tendance sur 3 semaines, avec au moins 2 semaines de pesées.
        let since = Calendar.current.date(byAdding: .day, value: -21, to: .now) ?? .now
        let recent = weights.filter { $0.date >= since }
        guard let first = recent.first?.date, let last = recent.last?.date,
              last.timeIntervalSince(first) >= 14 * 86_400,
              let trend = NutritionTrendView.weeklyTrend(recent) else { return nil }
        let pace = Fmt.weight(abs(trend)) + " kg par semaine"

        if goalWeight > current + 0.5 {
            // Prise de masse.
            if trend < 0.15 {
                return Advice(delta: 150, text: "Ton poids \(trend < 0 ? "baisse" : "stagne") (\(trend >= 0 ? "+" : "−")\(pace)) alors que tu vises \(Fmt.weight(goalWeight)) kg. Passe à \(goalKcal + 150) kcal par jour.")
            }
            if trend > 0.6 {
                return Advice(delta: -100, text: "Tu prends +\(pace) : un peu vite pour du muscle propre. Passe à \(goalKcal - 100) kcal par jour.")
            }
        } else if goalWeight < current - 0.5 {
            // Perte de poids.
            if trend > -0.15 {
                return Advice(delta: -150, text: "Ton poids ne baisse pas encore alors que tu vises \(Fmt.weight(goalWeight)) kg. Passe à \(goalKcal - 150) kcal par jour.")
            }
            if trend < -0.9 {
                return Advice(delta: 100, text: "Tu perds −\(pace) : trop vite pour garder ton muscle. Passe à \(goalKcal + 100) kcal par jour.")
            }
        }
        return nil
    }

    /// Applique la proposition : nouvel objectif de calories (appli et widgets).
    static func apply(_ advice: Advice) {
        let d = UserDefaults.standard
        let current = d.integer(forKey: "goalKcal") > 0 ? d.integer(forKey: "goalKcal") : 2600
        d.set(max(1200, current + advice.delta), forKey: "goalKcal")
        d.set(Date.now.timeIntervalSince1970, forKey: lastChangeKey)
        Dayscore.syncGoals()
    }

    /// « Plus tard » : la proposition revient dans 2 semaines si la tendance n'a pas changé.
    static func dismiss() {
        UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: dismissedKey)
    }
}

/// Bandeau de proposition : le constat, et « Appliquer » / « Plus tard ».
struct CalorieAdviceBanner: View {
    let advice: CalorieCoach.Advice
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: advice.delta > 0 ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.sun)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ajuste tes calories")
                        .font(.system(size: 16, weight: .semibold))
                    Text(advice.text)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                Button {
                    CalorieCoach.dismiss()
                    done()
                } label: {
                    Text("Plus tard")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                }
                .buttonStyle(.glass)
                Button {
                    CalorieCoach.apply(advice)
                    done()
                } label: {
                    Text("\(advice.delta > 0 ? "+" : "−")\(abs(advice.delta)) kcal")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                }
                .buttonStyle(.glass)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .glassPanel(radius: Theme.panelRadius, tint: Theme.sun)
    }
}
