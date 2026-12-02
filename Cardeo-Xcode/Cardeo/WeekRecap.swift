import SwiftUI
import SwiftData
import UIKit

// MARK: - Données

/// Charge qui a augmenté sur un exercice pendant la semaine.
struct LoadGain: Identifiable {
    let name: String
    let before: Double
    let now: Double
    var id: String { name }
    var gain: Double { now - before }
}

/// Bilan d'une semaine (du lundi au dimanche), calculé à partir de ce qui est déjà enregistré.
struct WeekRecap: Identifiable {
    let id: String
    let start: Date
    let days: [DayPoint]
    let sessions: Int
    let cardsPlayed: Int
    let cardsTotal: Int
    let volume: Double
    let minutes: Int
    let gains: [LoadGain]
    let steps: Int
    let bestStepsDay: (date: Date, steps: Int)?
    let weightStart: Double?
    let weightEnd: Double?
    let unlocks: [Unlock]
    let jokers: Int

    var average: Int { days.isEmpty ? 0 : days.map(\.value).reduce(0, +) / days.count }
    var best: DayPoint? { days.max { $0.value < $1.value } }
    var end: Date { Calendar.current.date(byAdding: .day, value: 6, to: start) ?? start }
    var hasData: Bool { sessions > 0 || steps > 0 || days.contains { $0.value > 0 } }

    /// « Du 24 au 30 novembre ».
    var dateRange: String {
        let f = Date.FormatStyle.dateTime.day().locale(Theme.fr)
        let g = Date.FormatStyle.dateTime.day().month(.wide).locale(Theme.fr)
        return "Du \(start.formatted(f)) au \(end.formatted(g))"
    }

    /// Bilan de la semaine qui contient `date`.
    @MainActor
    static func make(weekOf date: Date, cards: [Card], logs: [SessionLog], setLogs: [SetLog],
                     meals: [MealLog], weightLogs: [WeightLog]) -> WeekRecap {
        let cal = Calendar.current
        let start = Week.start(date)
        let dayList = Week.days(date)
        let endExclusive = cal.date(byAdding: .day, value: 7, to: start) ?? start
        func inWeek(_ d: Date) -> Bool { d >= start && d < endExclusive }

        let points = dayList.map { DayPoint(date: $0, value: Dayscore.parts(on: $0, logs: logs, meals: meals).total) }
        let weekLogs = logs.filter { inWeek($0.date) }

        // Charges : meilleure charge de la semaine contre la meilleure d'avant.
        var gains: [LoadGain] = []
        let byExercise = Dictionary(grouping: setLogs) { Progression.key($0.exercise) }
        for (_, sets) in byExercise {
            let thisWeek = sets.filter { inWeek($0.date) }
            let before = sets.filter { $0.date < start }
            guard let top = thisWeek.map(\.kg).max(), let previous = before.map(\.kg).max(),
                  previous > 0, top > previous else { continue }
            let name = thisWeek.max { $0.date < $1.date }?.exercise ?? ""
            gains.append(LoadGain(name: name, before: previous, now: top))
        }
        gains.sort { $0.gain > $1.gain }

        // Pas.
        let stepDays = dayList.map { (date: $0, steps: Dayscore.steps(on: $0)) }
        let bestSteps = stepDays.max { $0.steps < $1.steps }

        // Poids : première et dernière pesée de la semaine (manuelles et Apple Santé).
        var weights = weightLogs.map { (date: $0.date, kg: $0.kg) }
        weights += Health.shared.snapshot?.weights ?? []
        let weekWeights = weights.filter { inWeek($0.date) }.sorted { $0.date < $1.date }

        return WeekRecap(
            id: Week.id(date),
            start: start,
            days: points,
            sessions: weekLogs.count,
            cardsPlayed: Set(weekLogs.map(\.cardKey)).count,
            cardsTotal: cards.count,
            volume: weekLogs.reduce(0) { $0 + $1.volume },
            minutes: weekLogs.reduce(0) { $0 + $1.durationSeconds } / 60,
            gains: Array(gains.prefix(3)),
            steps: stepDays.reduce(0) { $0 + $1.steps },
            bestStepsDay: (bestSteps?.steps ?? 0) > 0 ? bestSteps : nil,
            weightStart: weekWeights.first?.kg,
            weightEnd: weekWeights.count > 1 ? weekWeights.last?.kg : nil,
            unlocks: AchievementCenter.shared.unlocks.filter { inWeek($0.date) }.sorted { $0.date < $1.date },
            jokers: JokerCenter.shared.history.filter { inWeek($0) }.count
        )
    }

    /// La semaine qui vient de se terminer.
    @MainActor
    static func lastWeek(cards: [Card], logs: [SessionLog], setLogs: [SetLog],
                         meals: [MealLog], weightLogs: [WeightLog]) -> WeekRecap {
        let previous = Calendar.current.date(byAdding: .day, value: -1, to: Week.start()) ?? .now
        return make(weekOf: previous, cards: cards, logs: logs, setLogs: setLogs, meals: meals, weightLogs: weightLogs)
    }
}

// MARK: - Stories

/// « Ta semaine » : cinq écrans qui défilent seuls, comme des stories (quelques secondes chacun).
/// Toucher à droite passe au suivant, à gauche revient au précédent.
struct WeekRecapView: View {
    let recap: WeekRecap
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0
    /// Début de l'écran affiché : la barre de progression en haut se remplit à partir de là.
    @State private var pageStart = Date.now
    /// Durée d'affichage de chaque écran avant de passer au suivant.
    private static let pageDuration: Double = 6
    @State private var shareImage: Image?

    private let pageCount = 5
    private static let palettes: [[Color]] = [
        [Theme.violet, Theme.electric, Theme.magenta, Theme.violet],
        [Theme.ember, Theme.magenta, Color(hex: "FF7A00"), Theme.ember],
        [Color(hex: "FF7A00"), Theme.sun, Theme.ember, Color(hex: "FF7A00")],
        [Theme.cyan, Theme.electric, Theme.ultramarine, Theme.cyan],
        [Theme.lilac, Theme.cyan, Theme.magenta, Theme.sun]
    ]

    var body: some View {
        ZStack(alignment: .top) {
            AuroraBackground(colors: Self.palettes[page], intensity: 0.9)
                .animation(.easeInOut(duration: 0.6), value: page)
            // Zones de toucher : gauche = précédent, droite = suivant.
            HStack(spacing: 0) {
                Color.clear.contentShape(Rectangle())
                    .onTapGesture { go(-1) }
                Color.clear.contentShape(Rectangle())
                    .onTapGesture { go(1) }
            }
            .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                topBar
                Group {
                    switch page {
                    case 0: overview
                    case 1: training
                    case 2: progress
                    case 3: walking
                    default: wins
                    }
                }
                .id(page)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 24)), removal: .opacity))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .allowsHitTesting(page == pageCount - 1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, Theme.margin)
        }
        .sensoryFeedback(Haptic.change, trigger: page)
        .task { shareImage = Self.renderShare(recap) }
        // Passage automatique à l'écran suivant (le dernier reste affiché).
        .task(id: page) {
            guard page < pageCount - 1 else { return }
            try? await Task.sleep(for: .seconds(Self.pageDuration))
            if !Task.isCancelled { go(1) }
        }
    }

    private func go(_ delta: Int) {
        let next = page + delta
        guard next >= 0, next < pageCount else { return }
        pageStart = .now
        withAnimation(Motion.standard) { page = next }
    }

    private var topBar: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Les rectangles se remplissent pendant que l'écran est affiché, comme des stories.
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
                let current = min(1, max(0, ctx.date.timeIntervalSince(pageStart) / Self.pageDuration))
                HStack(spacing: 4) {
                    ForEach(0..<pageCount, id: \.self) { i in
                        let fill = i < page ? 1 : (i == page ? current : 0)
                        Capsule()
                            .fill(.white.opacity(0.25))
                            .overlay(alignment: .leading) {
                                GeometryReader { g in
                                    Capsule()
                                        .fill(.white.opacity(0.95))
                                        .frame(width: g.size.width * fill)
                                }
                            }
                            .frame(height: 3)
                    }
                }
            }
            HStack {
                Eyebrow("Ta semaine · \(recap.dateRange)")
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 34, height: 34)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Fermer")
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 28)
    }

    // MARK: Pages

    private var overview: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Dayscore moyen")
                .font(.system(size: 20, weight: .semibold))
            Text("\(recap.average)")
                .font(Typo.display(140))
                .tracking(Typo.displayTracking(140))
                .padding(.leading, -6)
            // Les 7 jours, en barres.
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(recap.days) { d in
                    VStack(spacing: 6) {
                        Capsule()
                            .fill(d.value >= 100 ? Theme.sun : Color.white.opacity(d.value > 0 ? 0.9 : 0.25))
                            .frame(height: max(6, CGFloat(min(d.value, 120)) * 1.3))
                        Text(d.date.formatted(.dateTime.weekday(.narrow).locale(Theme.fr)).uppercased())
                            .font(.system(size: 12, weight: .semibold))
                            .opacity(0.75)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 180, alignment: .bottom)
            .padding(.top, 10)
            if let best = recap.best, best.value > 0 {
                Text("Meilleure journée : \(best.date.formatted(.dateTime.weekday(.wide).locale(Theme.fr))) · \(best.value)")
                    .font(.system(size: 18, weight: .medium))
                    .padding(.top, 14)
            }
        }
    }

    private var training: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("\(recap.sessions)")
                .font(Typo.display(140))
                .tracking(Typo.displayTracking(140))
                .padding(.leading, -6)
            Text(recap.sessions > 1 ? "séances cette semaine" : "séance cette semaine")
                .font(.system(size: 24, weight: .semibold))
                .padding(.top, -14)
            statLine("rectangle.stack.fill", "\(recap.cardsPlayed) / \(recap.cardsTotal) cartes jouées")
            statLine("scalemass.fill", "\(Fmt.kg(recap.volume)) kg soulevés")
            statLine("clock.fill", "\(recap.minutes / 60) h \(String(format: "%02d", recap.minutes % 60)) d’entraînement")
        }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(recap.gains.isEmpty ? "Charges stables" : "Plus lourd que jamais")
                .font(Typo.display(48))
                .tracking(Typo.displayTracking(48))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            if recap.gains.isEmpty {
                Text("Aucun record de charge cette semaine. La semaine prochaine, vise +2,5 kg sur un exercice.")
                    .font(.system(size: 20, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(recap.gains) { g in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("+\(Fmt.weight(g.gain)) kg")
                            .font(Typo.display(44))
                            .tracking(Typo.displayTracking(44))
                        Text("\(g.name) · \(Fmt.weight(g.before)) → \(Fmt.weight(g.now)) kg")
                            .font(.system(size: 17, weight: .medium))
                            .opacity(0.9)
                    }
                }
            }
        }
    }

    private var walking: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(recap.steps.formatted(.number.locale(Theme.fr)))
                .font(Typo.display(84))
                .tracking(Typo.displayTracking(84))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.leading, -4)
            Text("pas · environ \(Int((Double(recap.steps) * 0.00075).rounded())) km")
                .font(.system(size: 24, weight: .semibold))
                .padding(.top, -12)
            statLine("figure.walk", "\((recap.steps / 7).formatted(.number.locale(Theme.fr))) pas par jour en moyenne")
            if let best = recap.bestStepsDay {
                statLine("star.fill", "Record : \(best.steps.formatted(.number.locale(Theme.fr))) pas \(best.date.formatted(.dateTime.weekday(.wide).locale(Theme.fr)))")
            }
            if let a = recap.weightStart, let b = recap.weightEnd {
                let diff = b - a
                statLine("scalemass", "Poids : \(Fmt.weight(a)) → \(Fmt.weight(b)) kg (\(diff >= 0 ? "+" : "−")\(Fmt.weight(abs(diff))))")
            }
        }
    }

    private var wins: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("\(recap.unlocks.count)")
                .font(Typo.display(140))
                .tracking(Typo.displayTracking(140))
                .padding(.leading, -6)
            Text(recap.unlocks.count > 1 ? "succès obtenus" : "succès obtenu")
                .font(.system(size: 24, weight: .semibold))
                .padding(.top, -14)
            if !recap.unlocks.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 10) {
                    ForEach(recap.unlocks.suffix(10)) { u in
                        if let a = u.achievement {
                            MedalView(achievement: a, tier: u.tier, size: 52)
                        }
                    }
                }
            }
            if recap.jokers > 0 {
                statLine("suit.spade.fill", recap.jokers > 1 ? "\(recap.jokers) défis Joker relevés" : "1 défi Joker relevé")
            }
            Spacer()
            HStack(spacing: 10) {
                if let shareImage {
                    ShareLink(item: shareImage, preview: SharePreview("Ma semaine · Cardeo", image: shareImage)) {
                        Label("Partager", systemImage: "square.and.arrow.up")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
                Button { dismiss() } label: {
                    Text("C’est parti pour la suite")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
            }
            .padding(.bottom, 8)
        }
    }

    private func statLine(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 18, weight: .medium))
    }

    // MARK: Partage

    /// Image story du bilan de la semaine.
    @MainActor
    static func renderShare(_ recap: WeekRecap) -> Image? {
        let card = VStack(alignment: .leading, spacing: 10) {
            Text("CARDEO")
                .font(Typo.display(18))
                .tracking(4)
                .opacity(0.85)
            Text("MA SEMAINE · \(recap.dateRange.uppercased(with: Theme.fr))")
                .font(.system(size: 12, weight: .semibold))
                .tracking(1.6)
                .opacity(0.85)
                .padding(.top, 30)
            Text("\(recap.average)")
                .font(Typo.display(120))
            Text("Dayscore moyen")
                .font(.system(size: 18, weight: .semibold))
                .padding(.top, -10)
            Spacer()
            Label("\(recap.sessions) séances · \(Fmt.kg(recap.volume)) kg", systemImage: "dumbbell.fill")
            Label("\(recap.steps.formatted(.number.locale(Theme.fr))) pas", systemImage: "figure.walk")
            if let g = recap.gains.first {
                Label("+\(Fmt.weight(g.gain)) kg · \(g.name)", systemImage: "arrow.up.right")
            }
            Label("\(recap.unlocks.count) succès", systemImage: "medal.fill")
            Spacer()
        }
        .font(.system(size: 17, weight: .medium))
        .foregroundStyle(.white)
        .padding(32)
        .frame(width: 360, height: 640, alignment: .leading)
        .background {
            ZStack {
                Theme.ink
                RadialGradient(colors: [Theme.violet.opacity(0.9), .clear], center: .top, startRadius: 0, endRadius: 420)
                RadialGradient(colors: [Theme.magenta.opacity(0.8), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 380)
            }
        }
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) }
    }
}
