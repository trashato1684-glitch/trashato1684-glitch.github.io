import SwiftUI

extension Fmt {
    static func hours(_ h: Double) -> String {
        let minutes = Int((h * 60).rounded())
        return "\(minutes / 60) h " + String(format: "%02d", minutes % 60)
    }
}

/// Bloc « Récupération » : sommeil, VFC, fréquence cardiaque au repos et pas, lus dans Apple Santé.
struct RecoveryPanel: View {
    private var health: Health { .shared }

    var body: some View {
        if !health.isAvailable {
            EmptyView()
        } else if !health.connected {
            ConnectHealthCard()
        } else if let s = health.snapshot, s.hasAnyData {
            content(s)
        } else if health.isLoading {
            HStack {
                ProgressView()
                Text("Lecture d’Apple Santé…")
                    .font(Typo.label)
                    .foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .glassPanel()
        } else {
            Text("Aucune donnée dans Apple Santé pour l’instant. Vérifie les autorisations de Cardeo dans Réglages › Santé › Accès aux données.")
                .font(.system(size: 14))
                .foregroundStyle(Theme.secondary)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassPanel()
        }
    }

    private func content(_ s: HealthSnapshot) -> some View {
        VStack(spacing: 10) {
            // Pas de note de récupération à part : sommeil, VFC et FC entrent déjà dans le Dayscore.
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                StatTile(label: "Sommeil", value: s.sleepHours.map(Fmt.hours) ?? "—",
                         note: s.sleepHours.map { $0 >= 7 ? "Bonne nuit" : "Nuit courte" },
                         noteColor: (s.sleepHours ?? 8) >= 7 ? Theme.positive : Theme.warning)
                StatTile(label: "VFC", value: s.hrv.map { "\(Int($0.rounded()))" } ?? "—", unit: s.hrv == nil ? "" : "ms",
                         note: Self.compare(s.hrv, s.hrvBaseline, higherIsBetter: true),
                         noteColor: Self.compareColor(s.hrv, s.hrvBaseline, higherIsBetter: true))
                StatTile(label: "FC au repos", value: s.restingHR.map { "\(Int($0.rounded()))" } ?? "—", unit: s.restingHR == nil ? "" : "bpm",
                         note: Self.compare(s.restingHR, s.restingHRBaseline, higherIsBetter: false),
                         noteColor: Self.compareColor(s.restingHR, s.restingHRBaseline, higherIsBetter: false))
            }
            ForEach(s.workoutsToday) { w in
                HStack(spacing: 12) {
                    Image(systemName: w.symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .glassEffect(.regular, in: .circle)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Apple Watch · " + w.date.formatted(.dateTime.hour().minute().locale(Theme.fr)))
                            .font(Typo.label)
                            .foregroundStyle(Theme.secondary)
                        Text("\(w.name) · \(w.minutes) min")
                            .font(.system(size: 15, weight: .medium))
                    }
                    Spacer()
                }
                .padding(12)
                .glassPanel(radius: Theme.panelRadius)
            }
        }
    }

    static func verdict(_ r: Int) -> String {
        r >= 70 ? "Prêt à pousser" : (r >= 45 ? "Séance normale" : "Plutôt une journée calme")
    }

    static func color(_ r: Int) -> Color {
        r >= 70 ? Theme.positive : (r >= 45 ? Theme.warning : Theme.negative)
    }

    static func compare(_ value: Double?, _ base: Double?, higherIsBetter: Bool) -> String? {
        guard let value, let base, base > 0 else { return nil }
        let pct = Int(((value / base - 1) * 100).rounded())
        if pct == 0 { return "Comme d’habitude" }
        return (pct > 0 ? "+" : "−") + "\(abs(pct)) % vs moyenne"
    }

    static func compareColor(_ value: Double?, _ base: Double?, higherIsBetter: Bool) -> Color {
        guard let value, let base, base > 0 else { return Theme.secondary }
        let ratio = value / base
        if abs(ratio - 1) < 0.03 { return Theme.secondary }
        return (ratio > 1) == higherIsBetter ? Theme.positive : Theme.warning
    }
}

/// Invitation à connecter Apple Santé.
struct ConnectHealthCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "heart.text.square.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Theme.magenta)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connecte Apple Santé")
                        .font(.system(size: 17, weight: .semibold))
                    Text("Sommeil, VFC, pas et séances de ta montre rendent ton Dayscore plus juste.")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button {
                Task { await Health.shared.connect() }
            } label: {
                Text("Connecter")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
            }
            .buttonStyle(.glass)
        }
        .padding(16)
        .glassPanel(tint: Theme.magenta)
    }
}

/// « Pourquoi ta note bouge aujourd'hui » : +4 Régularité, −2 Sommeil…
struct ScoreFactorsList: View {
    let factors: [ScoreFactor]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ce qui fait bouger ta note aujourd’hui")
                .font(Typo.label)
                .foregroundStyle(Theme.secondary)
            if factors.isEmpty {
                Text("Rien pour l’instant : valide une séance pour faire monter ta note.")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.8))
            }
            ForEach(factors) { f in
                HStack(spacing: 10) {
                    Image(systemName: f.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(.white.opacity(0.12)))
                    Text(f.label)
                        .font(.system(size: 15, weight: .medium))
                    Spacer()
                    Text(f.points == 0 ? "0" : (f.points > 0 ? "+" : "−") + "\(abs(f.points))")
                        .font(Typo.metric(20))
                        .monospacedDigit()
                        .foregroundStyle(f.points > 0 ? Theme.positive : (f.points < 0 ? Theme.warning : Theme.secondary))
                        .contentTransition(.numericText(value: Double(f.points)))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel()
    }
}

/// Bloc « Pas » de l'écran Dayscore : les pas du jour en grand, l'objectif, et les points gagnés.
struct StepsPanel: View {
    @AppStorage("goalSteps") private var goal = 10_000
    private var health: Health { .shared }

    var body: some View {
        if !health.isAvailable {
            EmptyView()
        } else if !health.connected {
            ConnectHealthCard()
        } else {
            content(health.snapshot?.steps ?? 0)
        }
    }

    private func content(_ steps: Int) -> some View {
        let points = HealthSnapshot.stepPoints(steps)
        let ratio = min(1, Double(steps) / Double(max(1, goal)))
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "figure.walk")
                    .font(.system(size: 15, weight: .semibold))
                Text("Aujourd’hui")
                    .font(Typo.label)
                    .foregroundStyle(Theme.secondary)
                Spacer()
                Text(points > 0 ? "+\(points) pts au Dayscore" : "0 pt")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(points > 0 ? Theme.positive : Theme.secondary)
                    .contentTransition(.numericText(value: Double(points)))
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(steps.formatted(.number.locale(Theme.fr)))
                    .font(Typo.display(Typo.medium))
                    .tracking(Typo.displayTracking(Typo.medium))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText(value: Double(steps)))
                Text("/ \(goal.formatted(.number.locale(Theme.fr))) pas")
                    .font(Typo.metric(17))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            Capsule()
                .fill(.white.opacity(0.12))
                .frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { g in
                        Capsule()
                            .fill(LinearGradient(colors: [Theme.cyan, Theme.violet], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(8, g.size.width * ratio))
                            .shadow(color: Theme.cyan.opacity(0.6), radius: 6)
                    }
                }
                .animation(Motion.gentle, value: ratio)
            Text(hint(steps, points))
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.8))
        }
        .padding(16)
        .glassPanel(tint: Theme.cyan)
    }

    private func hint(_ steps: Int, _ points: Int) -> String {
        if points >= HealthSnapshot.maxStepPoints { return "Maximum atteint : tes pas te rapportent +\(points) pts aujourd’hui." }
        let next = (points + 1) * HealthSnapshot.stepsPerPoint - steps
        return "Encore \(next.formatted(.number.locale(Theme.fr))) pas pour +1 pt."
    }
}
