import WidgetKit
import SwiftUI
import SwiftData

// MARK: - Données affichées

struct CardSnapshot {
    let key: String
    let name: String
    let subtitle: String
    let category: String
    let detail: String
    let symbol: String
    let palette: CardPalette
}

struct CardeoEntry: TimelineEntry {
    let date: Date
    let score: Int
    let delta: Int
    let streak: Int
    let week: [Int]
    let card: CardSnapshot?
    let weekDone: Bool
    /// Écran verrouillé : « Encore +28 pts · marche 25 min ».
    var hint: String = ""

    static let sample = CardeoEntry(
        date: .now, score: 72, delta: 3, streak: 6, week: [64, 70, 68, 72, 75, 74, 72],
        card: CardSnapshot(key: "push", name: "Push", subtitle: "Pecs · Épaules · Triceps", category: "Hypertrophie",
                           detail: "6 exercices · 55 min", symbol: "arrow.up.forward",
                           palette: CardPalette(a: "FF3B1F", b: "FFD43B", c: "E8165A")),
        weekDone: false, hint: "Encore +28 pts · marche 25 min")
}

struct CardeoProvider: TimelineProvider {
    func placeholder(in context: Context) -> CardeoEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (CardeoEntry) -> Void) {
        completion(context.isPreview ? .sample : Self.load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CardeoEntry>) -> Void) {
        let entry = Self.load()
        let cal = Calendar.current
        // Toutes les 30 min (l'écran verrouillé suit les pas d'assez près) ; l'appli le rafraîchit aussi
        // à chaque fois qu'on la quitte.
        let next = cal.date(byAdding: .minute, value: 30, to: .now) ?? .now
        let tomorrow = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: .now) ?? .now)
        completion(Timeline(entries: [entry], policy: .after(min(next, tomorrow))))
    }

    /// Lit les données de l'appli (App Group) et calcule ce qu'il faut afficher.
    static func load() -> CardeoEntry {
        let context = ModelContext(SharedStore.makeContainer())
        // Les cartes du deck affiché dans l'onglet Fitness (relu à chaque calcul : l'appli a pu en changer).
        DeckStore.shared.reload()
        let library = (try? context.fetch(FetchDescriptor<Card>(sortBy: [SortDescriptor(\.position)]))) ?? []
        let cards = DeckStore.shared.members(.fitness, of: library, key: \.key)
        let logs = (try? context.fetch(FetchDescriptor<SessionLog>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
        let deck = TrainingDeckState(cards: cards, logs: logs,
                                     raw: UserDefaults.cardeo.string(forKey: "trainingQueue") ?? "",
                                     rawWeek: UserDefaults.cardeo.string(forKey: "trainingQueueWeek") ?? "")
        let meals = (try? context.fetch(FetchDescriptor<MealLog>())) ?? []
        let week = Dayscore.daily(logs: logs, meals: meals, days: 7).map(\.value)
        let score = week.last ?? 0
        let delta = score - (week.dropLast().last ?? score)
        let card = deck.front.map { c in
            CardSnapshot(key: c.key, name: c.name, subtitle: c.subtitle, category: c.categoryKind.label,
                         detail: c.isRest ? "\(c.targetMinutes) min · \(c.steps.count) étapes"
                                          : "\(c.exercises.count) exercices · \(c.targetMinutes) min",
                         symbol: MotifKind.of(c).symbol, palette: c.palette)
        }
        let parts = Dayscore.parts(on: .now, logs: logs, meals: meals)
        let doneToday = logs.contains { Calendar.current.isDateInToday($0.date) }
        return CardeoEntry(date: .now, score: score, delta: delta, streak: Dayscore.streak(logs: logs),
                           week: week, card: card, weekDone: deck.front == nil && !cards.isEmpty,
                           hint: hint(parts: parts, nextCard: doneToday ? nil : deck.front))
    }

    /// Les points qu'il reste, et la façon la plus rentable d'en prendre (points par minute d'effort).
    static func hint(parts: Dayscore.Parts, nextCard: Card?) -> String {
        if parts.total > 100 { return "Au-delà de 100. Bravo !" }
        if parts.left == 0 { return "Journée parfaite" }
        let hour = Calendar.current.component(.hour, from: .now)
        var options: [(text: String, rate: Double)] = []
        if let card = nextCard, parts.sessionLeft > 0, hour < 22 {
            options.append(("joue \(card.name)", Double(parts.sessionLeft) / Double(max(5, card.targetMinutes))))
        }
        if parts.stepsLeft > 0, hour < 22 {
            let left = max(0, Dayscore.goals.steps - Dayscore.steps(on: .now))
            let blocks: Double = (Double(left) / 100 / 5).rounded(.up)
            let minutes: Int = max(5, Int(blocks) * 5)
            options.append(("marche \(minutes) min", Double(parts.stepsLeft) / Double(minutes)))
        }
        if parts.foodLeft > 0 {
            options.append((parts.food == 0 ? "note ton repas" : "complète tes protéines", Double(parts.foodLeft) / 10))
        }
        let best = options.max { $0.rate < $1.rate }
        return "Encore +\(parts.left) pts" + (best.map { " · \($0.text)" } ?? "")
    }
}

// MARK: - Éléments communs

/// Fond aux couleurs de Cardeo (version fixe du fond de l'appli).
struct WidgetBackdrop: View {
    var colors: [Color] = Theme.aurora

    var body: some View {
        let c = colors
        ZStack {
            Theme.ink
            MeshGradient(width: 3, height: 3, points: LivingGradient.points(t: 0, a: 0), colors: [
                c[0].opacity(0.95), c[1 % c.count].opacity(0.95), c[2 % c.count].opacity(0.95),
                c[1 % c.count].opacity(0.4), Theme.ink, c[0].opacity(0.3),
                c[3 % c.count].opacity(0.55), Theme.ink.opacity(0.9), c[2 % c.count].opacity(0.45)
            ])
        }
    }
}

/// Dégradé fixe d'une carte.
struct WidgetCardGradient: View {
    let palette: CardPalette

    var body: some View {
        ZStack {
            MeshGradient(width: 3, height: 3, points: LivingGradient.points(t: 0, a: 0), colors: [
                palette.b, palette.a, palette.c,
                palette.a, palette.c, palette.a,
                palette.c, palette.a, palette.b
            ])
            LinearGradient(colors: [.white.opacity(0.22), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.45))
        }
    }
}

/// Petite courbe des 7 derniers jours.
struct Sparkline: View {
    let values: [Int]

    var body: some View {
        GeometryReader { g in
            let n = values.count
            let points: [CGPoint] = values.enumerated().map { i, v in
                CGPoint(x: n > 1 ? g.size.width * CGFloat(i) / CGFloat(n - 1) : g.size.width / 2,
                        y: g.size.height * (1 - CGFloat(min(100, max(0, v))) / 100))
            }
            ZStack {
                Path { p in
                    guard let first = points.first else { return }
                    p.move(to: first)
                    for pt in points.dropFirst() { p.addLine(to: pt) }
                }
                .stroke(LinearGradient(colors: [Theme.cyan, Theme.violet, Theme.magenta], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                if let last = points.last {
                    Circle().fill(.white).frame(width: 6, height: 6).position(last)
                }
            }
        }
    }
}

struct DeltaLabel: View {
    let delta: Int

    var body: some View {
        Label(delta == 0 ? "Stable" : (delta > 0 ? "+" : "−") + "\(abs(delta)) pts",
              systemImage: delta >= 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(delta >= 0 ? Theme.positive : Theme.warning)
    }
}

// MARK: - Petit widget : Dayscore

struct DayscoreWidgetView: View {
    let entry: CardeoEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("DAYSCORE")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.2)
                    .opacity(0.8)
                Spacer()
            }
            Spacer(minLength: 4)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(entry.score)")
                    .font(Typo.metric(52))
                    .tracking(Typo.displayTracking(52))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                Text("/100")
                    .font(.system(size: 14, weight: .light))
                    .opacity(0.6)
            }
            DeltaLabel(delta: entry.delta)
            Sparkline(values: entry.week)
                .frame(height: 20)
                .padding(.top, 8)
        }
        .foregroundStyle(.white)
        .containerBackground(for: .widget) { WidgetBackdrop() }
        .widgetURL(URL(string: "cardeo://dayscore"))
    }
}

// MARK: - Widget moyen : carte du jour + Dayscore

struct CardOfDayWidgetView: View {
    let entry: CardeoEntry

    var body: some View {
        HStack(spacing: 12) {
            cardTile
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("DAYSCORE")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.2)
                        .opacity(0.8)
                    Spacer()
                }
                Spacer(minLength: 2)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(entry.score)")
                        .font(Typo.metric(40))
                        .tracking(Typo.displayTracking(40))
                        .monospacedDigit()
                        .minimumScaleFactor(0.6)
                    Text("/100")
                        .font(.system(size: 12, weight: .light))
                        .opacity(0.6)
                }
                DeltaLabel(delta: entry.delta)
                Sparkline(values: entry.week)
                    .frame(height: 18)
                    .padding(.top, 6)
            }
            .frame(width: 118)
        }
        .foregroundStyle(.white)
        .containerBackground(for: .widget) {
            WidgetBackdrop(colors: entry.card.map { [$0.palette.a, $0.palette.c, $0.palette.a, $0.palette.b] } ?? Theme.aurora)
        }
        .widgetURL(URL(string: entry.card.map { "cardeo://card/\($0.key)" } ?? "cardeo://home"))
    }

    @ViewBuilder
    private var cardTile: some View {
        if let card = entry.card {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(card.category.uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.2)
                        .opacity(0.9)
                    Spacer()
                    Image(systemName: card.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(.white.opacity(0.18)))
                        .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 0.5))
                }
                Spacer(minLength: 2)
                Text(card.name)
                    .font(.system(size: 30, weight: .medium))
                    .tracking(-1.2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(card.subtitle)
                    .font(.system(size: 12))
                    .opacity(0.9)
                    .lineLimit(1)
                Text(card.detail)
                    .font(.system(size: 11, weight: .medium))
                    .opacity(0.85)
                    .padding(.top, 3)
                    .lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(WidgetCardGradient(palette: card.palette))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom),
                              lineWidth: 1))
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.positive)
                Spacer()
                Text(entry.weekDone ? "Semaine complète" : "Aucune carte")
                    .font(.system(size: 17, weight: .semibold))
                Text(entry.weekDone ? "Les cartes reviennent lundi." : "Ouvre Cardeo pour créer ton deck.")
                    .font(.system(size: 12))
                    .opacity(0.8)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.1)))
        }
    }
}

// MARK: - Écran verrouillé : Dayscore

/// Rectangle de l'écran verrouillé : la note, une barre, et la meilleure façon d'aller chercher les points.
struct LockScreenDayscoreView: View {
    let entry: CardeoEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(entry.score)")
                    .font(Typo.metric(22))
                    .monospacedDigit()
                Text("/100")
                    .font(.system(size: 11, weight: .semibold))
                    .opacity(0.7)
                Spacer(minLength: 4)
                Text("DAYSCORE")
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(1)
                    .opacity(0.7)
            }
            Gauge(value: Double(min(entry.score, 100)), in: 0...100) { EmptyView() }
                .gaugeStyle(.accessoryLinearCapacity)
                .widgetAccentable()
            Text(entry.hint)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .containerBackground(for: .widget) { Color.clear }
        .widgetURL(URL(string: "cardeo://dayscore"))
    }
}

// MARK: - Déclaration des widgets

struct LockScreenDayscoreWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CardeoLockDayscore", provider: CardeoProvider()) { entry in
            LockScreenDayscoreView(entry: entry)
        }
        .configurationDisplayName("Dayscore")
        .description("Ta note du jour et la meilleure façon d’aller chercher tes points.")
        .supportedFamilies([.accessoryRectangular])
    }
}

struct DayscoreWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CardeoDayscore", provider: CardeoProvider()) { entry in
            DayscoreWidgetView(entry: entry)
        }
        .configurationDisplayName("Dayscore")
        .description("Ta note du jour, sa tendance et ta série.")
        .supportedFamilies([.systemSmall])
    }
}

struct CardOfDayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CardeoCardOfDay", provider: CardeoProvider()) { entry in
            CardOfDayWidgetView(entry: entry)
        }
        .configurationDisplayName("Carte du jour")
        .description("La prochaine carte de ton deck et ton Dayscore. Touche pour l’ouvrir.")
        .supportedFamilies([.systemMedium])
    }
}

@main
struct CardeoWidgets: WidgetBundle {
    var body: some Widget {
        DayscoreWidget()
        CardOfDayWidget()
        LockScreenDayscoreWidget()
        RestLiveActivity()
    }
}
