import SwiftUI
import SwiftData
import Charts

struct DayscoreView: View {
    @Query(sort: \SessionLog.date, order: .reverse) private var logs: [SessionLog]
    @Query(sort: \MealLog.date, order: .reverse) private var meals: [MealLog]
    @State private var period: ChartPeriod = .day
    @State private var selected: Date?
    /// Passe à vrai à l'ouverture : la note monte depuis 0, la courbe se trace, les jauges se remplissent.
    @State private var drawn = false
    /// Bloc Récupération (sommeil, VFC, FC) : masqué, à activer dans les Réglages.
    @AppStorage("showRecovery") private var showRecovery = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Image du Dayscore du jour, prête à partager (story 9:16).
    @State private var shareImage: Image?
    /// Courbe et série déjà calculées : quand on fait glisser le doigt sur le graphique,
    /// seul le point choisi change, on ne recalcule pas tout l'historique à chaque image.
    @State private var cache = DayscoreCache()

    /// Courbe de la période (et série en cours), recalculées seulement quand les données changent.
    private func cachedPoints(today: Dayscore.Parts) -> [DayPoint] {
        let lastLog: Double = logs.first?.date.timeIntervalSince1970 ?? 0
        let lastMeal: Double = meals.first?.date.timeIntervalSince1970 ?? 0
        let stepDays: Int = Dayscore.stepsByDay.count
        let key: String = "\(period)|\(logs.count)|\(meals.count)|\(lastLog)|\(lastMeal)|\(today.total)|\(Dayscore.dayID(.now))|\(stepDays)"
        if cache.key != key {
            let since = [logs.last?.date, meals.last?.date].compactMap { $0 }.min()
            let buckets = period.buckets(since: since)
            cache.points = period.average(Dayscore.scores(from: buckets.first ?? .now, logs: logs, meals: meals),
                                          buckets: buckets, since: since)
            cache.streak = Dayscore.streak(logs: logs)
            cache.key = key
        }
        return cache.points
    }

    var body: some View {
        // Un point par jour, par semaine, par mois ou par année (moyenne des notes de la période).
        let today = Dayscore.parts(on: .now, logs: logs, meals: meals)
        let points = cachedPoints(today: today)
        let focus = selectedPoint(in: points) ?? points.last
        let focusIndex = focus.flatMap { f in points.firstIndex { $0.date == f.date } } ?? 0
        let previous = focusIndex > 0 ? points[focusIndex - 1].value : (focus?.value ?? 0)
        let delta = (focus?.value ?? 0) - previous
        let streak = cache.streak

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    LargeTitle(title: "Dayscore",
                               subtitle: streak > 1 ? "Série en cours · \(streak) jours consécutifs"
                                    : (streak == 1 ? "Série en cours · 1 jour" : "Valide une séance pour lancer ta série"))
                    // Partager le Dayscore du jour sur les réseaux (image au format story).
                    if let shareImage {
                        ShareLink(item: shareImage,
                                  preview: SharePreview("Mon Dayscore · Cardeo", image: shareImage)) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .glassEffect(.regular.interactive(), in: .circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Partager mon Dayscore")
                        .padding(.top, 6)
                        .transition(.opacity)
                    }
                }
                .reveal(0)

                VStack(alignment: .leading, spacing: 2) {
                    Text(focusLabel(focus))
                        .font(Typo.label)
                        .foregroundStyle(Theme.secondary)
                        .contentTransition(.opacity)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        let shown = drawn ? (focus?.value ?? 0) : 0
                        Text("\(shown)")
                            .font(Typo.metric(72))
                            .tracking(Typo.displayTracking(72))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(shown)))
                        Text("/100")
                            .font(Typo.metric(22))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    // Aujourd'hui : la note est une progression, pas un verdict.
                    if period == .day, let focus, Calendar.current.isDateInToday(focus.date) {
                        let left = today.left
                        Label(left > 0 ? "En cours · encore +\(left) pts possibles" : "Journée complète",
                              systemImage: left > 0 ? "hourglass" : "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(left > 0 ? Theme.cyan : Theme.positive)
                    } else {
                        Label(delta == 0 ? String("Stable") : (delta > 0 ? "+" : "−") + String(abs(delta)) + " pts",
                              systemImage: delta >= 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(delta >= 0 ? Theme.positive : Theme.warning)
                    }
                }
                .animation(Motion.snappy, value: focus?.date)
                .sensoryFeedback(Haptic.change, trigger: focus?.date)
                .reveal(1)

                PeriodPicker(period: $period)
                    .reveal(2)

                Chart {
                    ForEach(points) { p in
                        AreaMark(x: .value("Date", p.date), y: .value("Score", p.value))
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(LinearGradient(colors: [Theme.violet.opacity(0.55), .clear],
                                                            startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value("Date", p.date), y: .value("Score", p.value))
                            .interpolationMethod(.catmullRom)
                            .lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                            .foregroundStyle(LinearGradient(colors: [Theme.cyan, Theme.violet, Theme.magenta],
                                                            startPoint: .leading, endPoint: .trailing))
                    }
                    if let focus {
                        RuleMark(x: .value("Date", focus.date))
                            .foregroundStyle(.white.opacity(0.4))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                        PointMark(x: .value("Date", focus.date), y: .value("Score", focus.value))
                            .foregroundStyle(.white)
                            .symbolSize(70)
                    }
                }
                // Au-delà de 100 grâce aux succès : l'échelle s'agrandit.
                .chartYScale(domain: 0...max(100, (points.map(\.value).max() ?? 0) + 10))
                .chartYAxis {
                    AxisMarks(position: .trailing, values: [0, 25, 50, 75, 100]) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 5])).foregroundStyle(.white.opacity(0.15))
                        AxisValueLabel().foregroundStyle(.white.opacity(0.4))
                    }
                }
                .chartXAxis {
                    AxisMarks(values: ChartPeriod.axisDates(points.map(\.date))) { _ in
                        AxisValueLabel(format: period.axisFormat)
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }
                .chartXSelection(value: $selected)
                .frame(height: 190)
                // La courbe se trace de gauche à droite à l'ouverture de l'écran.
                .mask(alignment: .leading) {
                    GeometryReader { g in
                        Rectangle().frame(width: g.size.width * (drawn ? 1 : 0))
                    }
                }
                .animation(Motion.gentle, value: period)
                .reveal(3)

                // Les pas, mis en avant juste sous la courbe.
                SectionHeader("Pas").reveal(4)
                StepsPanel().reveal(4)
                // Une seule explication de la note : ce qui la fait bouger aujourd'hui (séance, régularité, santé).
                DayBreakdownList(factors: Dayscore.breakdown(logs: logs, meals: meals))
                    .reveal(5)
                if showRecovery {
                    SectionHeader("Récupération").reveal(6)
                    RecoveryPanel().reveal(6)
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(AuroraBackground())
        // L'image de partage suit la note du jour.
        .task(id: Dayscore.parts(on: .now, logs: logs, meals: meals).total) {
            let parts = Dayscore.parts(on: .now, logs: logs, meals: meals)
            let week = Dayscore.daily(logs: logs, meals: meals, days: 7)
            withAnimation(Motion.standard) { shareImage = DayscoreShareCard.render(parts: parts, week: week) }
        }
        .onAppear {
            if reduceMotion {
                drawn = true
            } else {
                withAnimation(.easeOut(duration: 1.1).delay(0.2)) { drawn = true }
            }
        }
        // Rejoue l'entrée à chaque visite de l'onglet.
        .onDisappear { drawn = false }
    }

    private func selectedPoint(in points: [DayPoint]) -> DayPoint? {
        guard let selected else { return nil }
        return points.min { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }
    }

    private func focusLabel(_ p: DayPoint?) -> String {
        guard let p else { return "Aujourd’hui" }
        let label = period.label(p.date)
        return period == .day ? label : label + " · moyenne"
    }
}

/// Ce qui compose la note du jour : séance /50, alimentation /30, pas /20, puis les bonus des succès.
struct DayBreakdownList: View {
    let factors: [ScoreFactor]

    private func maxPoints(_ f: ScoreFactor) -> Int? {
        switch f.label {
        case "Séance": return Dayscore.sessionMax
        case "Alimentation": return Dayscore.foodMax
        case "Pas": return Dayscore.stepsMax
        default: return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ta note du jour")
                .font(Typo.label)
                .foregroundStyle(Theme.secondary)
            ForEach(factors) { f in
                let max = maxPoints(f)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Image(systemName: f.symbol)
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(.white.opacity(0.12)))
                        Text(f.label)
                            .font(.system(size: 15, weight: .medium))
                        Spacer()
                        if let max {
                            Text("\(f.points)")
                                .font(Typo.metric(20))
                                .monospacedDigit()
                                .contentTransition(.numericText(value: Double(f.points)))
                            Text("/\(max)")
                                .font(Typo.label)
                                .foregroundStyle(Theme.secondary)
                        } else {
                            Text("+\(f.points)")
                                .font(Typo.metric(20))
                                .monospacedDigit()
                                .foregroundStyle(Theme.sun)
                        }
                    }
                    if let max {
                        Capsule()
                            .fill(.white.opacity(0.12))
                            .frame(height: 5)
                            .overlay(alignment: .leading) {
                                GeometryReader { g in
                                    Capsule()
                                        .fill(f.points >= max ? Theme.positive : Color.white)
                                        .frame(width: g.size.width * min(1, Double(f.points) / Double(Swift.max(1, max))))
                                }
                            }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel()
    }
}


// MARK: - Partage

/// Image du Dayscore du jour au format story (9:16) : la note en grand, ce qui l'a faite, et la semaine.
struct DayscoreShareCard: View {
    let parts: Dayscore.Parts
    let week: [DayPoint]

    private static let gold = [Color(hex: "FFE27A"), Theme.sun, Color(hex: "FF9F1C")]

    var body: some View {
        let over = parts.total > 100
        VStack(alignment: .leading, spacing: 0) {
            Text("CARDEO")
                .font(Typo.display(18))
                .tracking(4)
                .opacity(0.85)
            Spacer()
            Text("DAYSCORE · " + Fmt.dayLong(.now).uppercased(with: Theme.fr))
                .font(.system(size: 13, weight: .semibold))
                .tracking(2)
                .opacity(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(parts.total)")
                    .font(Typo.metric(130))
                    .tracking(Typo.displayTracking(130))
                    .foregroundStyle(over ? AnyShapeStyle(LinearGradient(colors: Self.gold, startPoint: .top, endPoint: .bottom))
                                          : AnyShapeStyle(.white))
                Text("/100")
                    .font(Typo.metric(28))
                    .opacity(0.6)
            }
            .padding(.leading, -4)
            Text(verdict)
                .font(.system(size: 20, weight: .semibold))
                .padding(.bottom, 26)

            VStack(spacing: 14) {
                row("Séance", parts.session, Dayscore.sessionMax, Theme.ember)
                row("Repas", parts.food, Dayscore.foodMax, Theme.sun)
                row("Pas", parts.steps, Dayscore.stepsMax, Theme.cyan)
                if parts.bonus > 0 {
                    HStack {
                        Text("Succès & Joker")
                        Spacer()
                        Text("+\(parts.bonus)").font(Typo.metric(18))
                    }
                    .font(.system(size: 15, weight: .semibold))
                }
            }
            .padding(18)
            .background(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous).fill(.black.opacity(0.28)))

            // La semaine : une barre par jour, aujourd'hui en blanc.
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(week.enumerated()), id: \.offset) { i, p in
                    VStack(spacing: 6) {
                        Capsule()
                            .fill(i == week.count - 1 ? Color.white : Color.white.opacity(0.35))
                            .frame(height: max(4, CGFloat(min(p.value, 110)) / 110 * 60))
                        Text(Self.letter(p.date))
                            .font(.system(size: 11, weight: .semibold))
                            .opacity(0.7)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 80, alignment: .bottom)
            .padding(.top, 22)
            Spacer()
            Text("Ma journée sur Cardeo")
                .font(.system(size: 15, weight: .semibold))
                .opacity(0.8)
        }
        .foregroundStyle(.white)
        .padding(32)
        .frame(width: 360, height: 640, alignment: .leading)
        .background {
            ZStack {
                Theme.ink
                LivingGradient(colors: [
                    Theme.electric, Theme.violet, Theme.magenta,
                    Theme.violet.opacity(0.5), Theme.ink, Theme.ember.opacity(0.5),
                    Theme.cyan.opacity(0.6), Theme.ink, Theme.magenta.opacity(0.6)
                ], speed: 1, amplitude: 0.2, time: 3)
                if over {
                    RadialGradient(colors: [Theme.sun.opacity(0.35), .clear], center: .top, startRadius: 0, endRadius: 420)
                }
            }
        }
    }

    private var verdict: String {
        if parts.total > 100 { return "Au-delà du maximum." }
        if parts.total >= 100 { return "Journée parfaite." }
        if parts.total >= 75 { return "Belle journée." }
        if parts.total >= 50 { return "En bonne voie." }
        return "La journée commence."
    }

    private func row(_ label: String, _ points: Int, _ max: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(.system(size: 15, weight: .semibold))
                Spacer()
                Text("\(points)").font(Typo.metric(18))
                Text("/\(max)").font(.system(size: 12, weight: .semibold)).opacity(0.6)
            }
            Capsule()
                .fill(.white.opacity(0.18))
                .frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { g in
                        Capsule().fill(color)
                            .frame(width: g.size.width * min(1, CGFloat(points) / CGFloat(Swift.max(1, max))))
                    }
                }
        }
    }

    private static func letter(_ date: Date) -> String {
        let i = (Calendar(identifier: .iso8601).component(.weekday, from: date) + 5) % 7
        return Week.letters[i]
    }

    @MainActor
    static func render(parts: Dayscore.Parts, week: [DayPoint]) -> Image? {
        let renderer = ImageRenderer(content: DayscoreShareCard(parts: parts, week: week))
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) }
    }
}


/// Mémoire de l'écran Dayscore (objet simple : la remplir ne redessine rien).
final class DayscoreCache {
    var key = ""
    var points: [DayPoint] = []
    var streak = 0
}
