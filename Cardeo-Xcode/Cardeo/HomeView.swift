import SwiftUI
import SwiftData
import Charts

struct HomeView: View {
    @Query(sort: \Card.position) private var cards: [Card]
    @Query(sort: \SessionLog.date, order: .reverse) private var logs: [SessionLog]
    @Query(sort: \Meal.position) private var meals: [Meal]
    @Query(sort: \MealLog.date, order: .reverse) private var mealLogs: [MealLog]
    @Query(sort: \WeightLog.date) private var weightLogs: [WeightLog]
    @AppStorage("goalWeight") private var goalWeight: Double = 0
    /// Change quand on répond au coach calories : le bandeau disparaît aussitôt.
    @State private var coachAnswered = 0
    @AppStorage("userName") private var userName = "Yann"
    @AppStorage("goalKcal") private var goalKcal = 2600
    @AppStorage("goalProtein") private var goalProtein = 160
    @AppStorage("trainingQueue", store: .cardeo) private var queueRaw = ""
    @AppStorage("trainingQueueWeek", store: .cardeo) private var queueWeek = ""
    @AppStorage("mealQueue") private var mealQueueRaw = ""
    /// Séance en cours (voir SessionDraft) : lu ici pour que la carte du jour se mette à jour.
    @AppStorage("sessionDraft") private var draftData: Data?
    @State private var showSettings = false
    @State private var openedCard: Card?
    /// Carte du jour lancée par « Commencer » : on arrive directement dans la séance.
    @State private var startingCard: Card?
    @State private var openedMeal: Meal?
    @State private var openedJoker: JokerDraw?
    @Namespace private var zoom

    /// Cartes et repas des decks affichés dans les onglets Fitness et Food.
    private var deckCards: [Card] { DeckStore.shared.members(.fitness, of: cards, key: \.key) }
    private var deckMeals: [Meal] { DeckStore.shared.members(.food, of: meals, key: \.key) }

    var body: some View {
        let deckCards = self.deckCards
        let deckMeals = self.deckMeals
        let deck = TrainingDeckState(cards: deckCards, logs: logs, raw: queueRaw, rawWeek: queueWeek)
        let series = Dayscore.daily(logs: logs, meals: mealLogs, days: 7)
        let todayScore = series.last?.value ?? 0
        let today = Dayscore.parts(on: .now, logs: logs, meals: mealLogs)
        let todayMeals = mealLogs.filter { Calendar.current.isDateInToday($0.date) }
        let eaten = Set(todayMeals.map(\.mealKey))
        let mealOrder = Queue.load(mealQueueRaw, keys: deckMeals.map(\.key))
        let nextMeal = mealOrder.compactMap { k in deckMeals.first { $0.key == k } }.first { !eaten.contains($0.key) }

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                hero(deck: deck, parts: today).reveal(0)

                // Séance du jour : la carte elle-même, avec ses couleurs vivantes. La toucher lance la séance,
                // directement sur l'écran de suivi (sans passer par le programme).
                if let card = deck.front, !logs.contains(where: { Calendar.current.isDateInToday($0.date) }) {
                    SectionHeader("Commencer une séance").reveal(1)
                    // Toucher la carte : son programme. Seul le bouton « Commencer » lance directement la séance.
                    todayCard(card)
                        .contentShape(Rectangle())
                        .onTapGesture { openedCard = card }
                        .accessibilityAddTraits(.isButton)
                    .cardTransitionSource(id: "card-" + card.key, in: zoom, radius: 30)
                    .reveal(1)
                }

                // Mon profil : semaine dernière, records, poids, régularité.
                SectionHeader("Mon profil").reveal(1)
                NavigationLink { ProfileView() } label: {
                    profileTile
                }
                .buttonStyle(.plain)
                .reveal(1)

                NavigationLink {
                    DayscoreView()
                } label: {
                    scoreTile(series: series, score: todayScore, parts: today,
                              tips: PointCoach.tips(parts: today, deck: deck, cards: deckCards, logs: logs, meals: deckMeals,
                                                    todayMeals: todayMeals, joker: JokerCenter.shared.active,
                                                    steps: Health.shared.snapshot?.steps ?? Dayscore.steps(on: .now)))
                }
                .buttonStyle(.plain)
                .reveal(1)

                // Carte Joker du jour : un défi surprise, valable jusqu'à minuit.
                if let joker = JokerCenter.shared.active {
                    Button { openedJoker = joker } label: {
                        JokerBanner(draw: joker)
                            .cardTransitionSource(id: "home-joker", in: zoom, radius: 24)
                    }
                    .buttonStyle(.plain)
                    .transition(.blurReplace)
                    .reveal(1)
                }

                // Coach calories : l'objectif suit la courbe de poids (au plus une proposition toutes les 2 semaines).
                if let advice = calorieAdvice {
                    CalorieAdviceBanner(advice: advice) {
                        withAnimation(Motion.standard) { coachAnswered += 1 }
                    }
                    .transition(.blurReplace)
                    .reveal(1)
                }

                // Mauvaise nuit ou VFC basse : Cardeo propose une carte Focus.
                if let focus = focusSuggestion(deck: deck), let recovery = Health.shared.snapshot?.recovery {
                    Button { openedCard = focus } label: {
                        focusBanner(focus, recovery: recovery)
                    }
                    .buttonStyle(.plain)
                    .transition(.blurReplace)
                    .reveal(1)
                }

                // Ta journée : les trois blocs de la note, et ce qu'il reste à faire pour chacun.
                SectionHeader("Ta journée").reveal(2)
                dayPlan(parts: today, deck: deck, todayMeals: todayMeals, nextMeal: nextMeal)
                    .reveal(3)

                // Mes succès : les derniers obtenus ; tous les succès en touchant le bloc.
                SectionHeader("Mes succès").reveal(4)
                NavigationLink { AchievementsView() } label: {
                    RecentAchievementsRow()
                }
                .buttonStyle(.plain)
                .reveal(5)

                // La récupération détaillée est sur l'écran Dayscore ; la dernière séance, sur la page de la carte.
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 8)
            .padding(.bottom, 110)
        }
        .scrollIndicators(.hidden)
        // Les couleurs de la carte du jour colorent tout l'Accueil.
        .background(AuroraBackground(colors: deck.front?.palette.aurora ?? Theme.aurora))
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showSettings) { SettingsView() }
        // Cartes et repas en plein écran, comme depuis les decks (la barre d'onglets ne bouge pas).
        .fullScreenCover(item: $openedCard) { card in
            CoverPage { CardIntroView(card: card) }
                .navigationTransition(.zoom(sourceID: "card-" + card.key, in: zoom))
        }
        .fullScreenCover(item: $startingCard) { card in
            CoverPage { CardIntroView(card: card, autoStart: true) }
                .navigationTransition(.zoom(sourceID: "card-" + card.key, in: zoom))
        }
        .fullScreenCover(item: $openedJoker) { draw in
            CoverPage { JokerPage(draw: draw) }
                .navigationTransition(.zoom(sourceID: "home-joker", in: zoom))
        }
        .fullScreenCover(item: $openedMeal) { meal in
            CoverPage { MealDetailView(meal: meal) }
                .navigationTransition(.zoom(sourceID: "meal-" + meal.key, in: zoom))
        }
    }

    // MARK: Accueil : salutation

    /// Haut de l'Accueil : la salutation du moment, un mot qui dit où en est la journée,
    /// et la séance du jour à lancer en un geste.
    private func hero(deck: TrainingDeckState, parts: Dayscore.Parts) -> some View {
        let doneToday = logs.contains { Calendar.current.isDateInToday($0.date) }
        let card = doneToday ? nil : deck.front
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Eyebrow(Fmt.dayLong(.now))
                    .foregroundStyle(.white.opacity(0.8))
                Spacer()
                // Réglages.
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Réglages")
            }
            Text("\(Self.greeting()),\n\(userName).")
                .font(Typo.display(Typo.medium))
                .tracking(Typo.displayTracking(Typo.medium))
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .padding(.top, 14)
            Text(message(card: card, doneToday: doneToday, parts: parts))
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        .foregroundStyle(.white)
        .padding(.top, 4)
        .padding(.bottom, 10)
    }

    /// « Bonjour », « Bonsoir » ou « Bonne nuit » selon l'heure.
    static func greeting(at date: Date = .now) -> String {
        let h = Calendar.current.component(.hour, from: date)
        switch h {
        case 5..<18: return "Bonjour"
        case 18..<23: return "Bonsoir"
        default: return "Bonne nuit"
        }
    }

    /// Une phrase chaleureuse qui dit où en est la journée.
    private func message(card: Card?, doneToday: Bool, parts: Dayscore.Parts) -> String {
        let h = Calendar.current.component(.hour, from: .now)
        if parts.total >= 100 { return "Journée parfaite. Tu peux être fier de toi." }
        if doneToday {
            return parts.left > 0 ? "Séance faite, bien joué. Encore \(parts.left) pts à aller chercher."
                                  : "Séance faite, bien joué. Profite du reste de ta journée."
        }
        if h >= 23 || h < 5 { return "Il est tard : le meilleur entraînement ce soir, c’est le sommeil." }
        guard let card else { return "Toutes tes cartes sont jouées cette semaine. Bravo, savoure." }
        if card.isRest { return "Aujourd’hui, on souffle : \(card.name) t’attend pour te ressourcer." }
        return h < 12 ? "\(card.name) t’attend aujourd’hui. Belle journée pour progresser."
                      : "\(card.name) t’attend. Il reste \(parts.left) pts à prendre aujourd’hui."
    }

    private var calorieAdvice: CalorieCoach.Advice? {
        _ = coachAnswered
        let weights = NutritionTrendView.mergedWeights(manual: weightLogs, health: Health.shared.snapshot?.weights ?? [], days: 60)
        return CalorieCoach.advice(weights: weights, goalWeight: goalWeight, goalKcal: goalKcal)
    }

    /// Bloc « Mon profil » : avatar, prénom et deux repères de la semaine dernière.
    private var profileTile: some View {
        let lastWeekStart = Calendar.current.date(byAdding: .day, value: -7, to: Week.start()) ?? .now
        let lastWeek = logs.filter { $0.date >= lastWeekStart && $0.date < Week.start() }
        return HStack(spacing: 12) {
            ProfileAvatar(name: userName, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(userName)
                    .font(.system(size: 17, weight: .semibold))
                Text(lastWeek.isEmpty ? "Ta semaine dernière, tes records, ton poids"
                     : "Semaine dernière : \(lastWeek.count) séance\(lastWeek.count > 1 ? "s" : "") · \(Fmt.kg(lastWeek.reduce(0) { $0 + $1.volume })) kg")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.secondary)
        }
        .foregroundStyle(.white)
        .padding(14)
        .glassPanel()
    }

    /// Note du jour présentée comme une progression : le chiffre, « en cours », et ce qu'il reste à gagner.
    private func scoreTile(series: [DayPoint], score: Int, parts: Dayscore.Parts, tips: [PointTip]) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Dayscore du jour")
                    .font(Typo.label)
                    .foregroundStyle(Theme.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(score)")
                        .font(Typo.metric(56))
                        .tracking(Typo.displayTracking(56))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(score)))
                    Text(parts.left > 0 ? "en cours" : "complet")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(parts.left > 0 ? .white.opacity(0.7) : Theme.positive)
                }
                scoreHint(parts: parts, tips: tips)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                Chart(series) { p in
                    AreaMark(x: .value("Jour", p.date), y: .value("Score", p.value))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(LinearGradient(colors: [Theme.violet.opacity(0.45), .clear],
                                                        startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Jour", p.date), y: .value("Score", p.value))
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round))
                        .foregroundStyle(LinearGradient(colors: [Theme.cyan, Theme.violet, Theme.magenta],
                                                        startPoint: .leading, endPoint: .trailing))
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartYScale(domain: 0...max(100, (series.map(\.value).max() ?? 0) + 10))
                .frame(width: 128, height: 52)
                Text("7 derniers jours")
                    .font(Typo.label)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .padding(16)
        .glassPanel()
    }

    /// Ligne bleue sous la note : « Encore +X pts possibles aujourd'hui », puis un conseil pour aller les chercher,
    /// puis de nouveau les points, puis le conseil suivant… Chaque texte reste 7 s, le temps de le lire.
    private func scoreHint(parts: Dayscore.Parts, tips: [PointTip]) -> some View {
        let headline = parts.left > 0 ? "Encore +\(parts.left) pts possibles aujourd’hui"
                                      : "Journée parfaite. Un succès te fera dépasser 100."
        var lines = [headline]
        for tip in tips { lines += [tip.advice, headline] }
        if lines.count > 1 { lines.removeLast() }
        let shownLines = lines
        return TimelineView(.periodic(from: .now, by: 7)) { ctx in
            let index = shownLines.count > 1 ? Int(ctx.date.timeIntervalSinceReferenceDate / 7) % shownLines.count : 0
            ZStack(alignment: .leading) {
                Text(shownLines[index])
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.cyan)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(shownLines[index])
                    .transition(.opacity.combined(with: .offset(y: 4)))
            }
            .animation(.easeInOut(duration: 0.7), value: index)
        }
    }

    // MARK: Ta journée

    private func dayPlan(parts: Dayscore.Parts, deck: TrainingDeckState, todayMeals: [MealLog], nextMeal: Meal?) -> some View {
        let session = logs.filter { Calendar.current.isDateInToday($0.date) }.max { $0.score < $1.score }
        let kcal = todayMeals.reduce(0) { $0 + $1.kcal }
        let protein = todayMeals.reduce(0) { $0 + $1.protein }
        let goals = Dayscore.goals
        let steps = Health.shared.snapshot?.steps ?? Dayscore.steps(on: .now)
        let sessionText: String = {
            if let session { return "Faite · \(session.cardName) · score \(session.score)" }
            if let card = deck.front { return "Carte du jour : \(card.name)" }
            return "Toutes les cartes jouées cette semaine"
        }()
        let foodText: String = {
            if todayMeals.isEmpty { return "Note ton premier repas" + (nextMeal.map { " · \($0.name)" } ?? "") }
            let kcalLeft = goals.kcal - kcal
            let protLeft = goals.protein - protein
            var bits: [String] = []
            if kcalLeft > goals.kcal / 10 { bits.append("encore ~\(kcalLeft.formatted(.number.locale(Theme.fr))) kcal") }
            else if kcalLeft < -(goals.kcal / 10) { bits.append("\((-kcalLeft).formatted(.number.locale(Theme.fr))) kcal de trop") }
            if protLeft > 0 { bits.append("\(protLeft) g de protéines") }
            return bits.isEmpty ? "Objectifs atteints" : bits.joined(separator: " · ").capitalizedFirst
        }()
        let stepsText = steps >= goals.steps
            ? "Objectif atteint · \(steps.formatted(.number.locale(Theme.fr))) pas"
            : "Encore \((goals.steps - steps).formatted(.number.locale(Theme.fr))) pas"
        return VStack(spacing: 0) {
            Button {
                if session == nil, let card = deck.front { openedCard = card }
            } label: {
                planRow(symbol: "dumbbell.fill", title: "Séance", detail: sessionText,
                        points: parts.session, max: Dayscore.sessionMax, color: Theme.ember)
            }
            .buttonStyle(.plain)
            Divider().overlay(.white.opacity(0.08))
            Button {
                if let nextMeal { openedMeal = nextMeal }
            } label: {
                planRow(symbol: "fork.knife", title: "Repas", detail: foodText,
                        points: parts.food, max: Dayscore.foodMax, color: Theme.sun)
            }
            .buttonStyle(.plain)
            Divider().overlay(.white.opacity(0.08))
            NavigationLink { DayscoreView() } label: {
                planRow(symbol: "figure.walk", title: "Pas", detail: stepsText,
                        points: parts.steps, max: Dayscore.stepsMax, color: Theme.cyan)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .glassPanel()
    }

    private func planRow(symbol: String, title: String, detail: String, points: Int, max: Int, color: Color) -> some View {
        let done = points >= max
        return HStack(spacing: 12) {
            ZStack {
                Circle().fill(done ? color : color.opacity(0.18))
                Image(systemName: done ? "checkmark" : symbol)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(done ? Color.black : color)
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                    Spacer()
                    Text("\(points)")
                        .font(Typo.metric(20))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(points)))
                    Text("/\(max)")
                        .font(Typo.label)
                        .foregroundStyle(Theme.secondary)
                }
                Capsule()
                    .fill(.white.opacity(0.12))
                    .frame(height: 4)
                    .overlay(alignment: .leading) {
                        GeometryReader { g in
                            Capsule()
                                .fill(color)
                                .frame(width: g.size.width * min(1, Double(points) / Double(Swift.max(1, max))))
                        }
                    }
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .foregroundStyle(.white)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    /// Carte Focus pas encore jouée cette semaine, proposée quand la récupération est basse.
    private func focusSuggestion(deck: TrainingDeckState) -> Card? {
        guard let recovery = Health.shared.snapshot?.recovery, recovery < 45 else { return nil }
        if deck.front?.categoryKind == .focus { return nil }
        return deckCards.first { $0.categoryKind == .focus && deck.playedOn[$0.key] == nil }
    }

    private func focusBanner(_ card: Card, recovery: Int) -> some View {
        let sleep = Health.shared.snapshot?.sleepHours
        return HStack(spacing: 12) {
            Image(systemName: "moon.zzz.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(card.palette.b)
                .symbolEffect(.pulse)
                .frame(width: 40, height: 40)
                .glassEffect(.regular, in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text("Récupération basse" + (sleep.map { " · \(Fmt.hours($0)) de sommeil" } ?? ""))
                    .font(Typo.label)
                    .foregroundStyle(Theme.secondary)
                Text("Et si tu jouais \(card.name) aujourd’hui ?")
                    .font(.system(size: 16, weight: .semibold))
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.secondary)
        }
        .padding(14)
        .glassPanel(radius: Theme.panelRadius, tint: card.palette.a)
    }

    private func deltaText(_ delta: Int, suffix: String) -> String {
        if delta == 0 { return "Stable" + suffix }
        return (delta > 0 ? "+" : "−") + String(abs(delta)) + " pts" + suffix
    }

    private func todayCard(_ card: Card) -> some View {
        todayCardBody(card)
    }

    private func todayCardBody(_ card: Card) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(card.name)
                        .font(Typo.display(Typo.medium))
                        .tracking(Typo.displayTracking(Typo.medium))
                        // Un peu d'air entre le nom et la ligne de dessous (le bas des lettres ne la frôle plus).
                        .padding(.bottom, -Typo.titleTrim(Typo.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(card.subtitle)
                        .font(.system(size: 15, weight: .regular))
                        .opacity(0.9)
                }
                Spacer()
                if draftData != nil, let draft = SessionDraft.current, draft.cardKey == card.key {
                    // Séance commencée : son chrono continue ; on la reprend en touchant la carte.
                    Label {
                        if let started = draft.startedAt {
                            Text(started, style: .timer).monospacedDigit()
                        } else {
                            Text("En cours")
                        }
                    } icon: {
                        Image(systemName: "play.fill")
                    }
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .staticPill()
                } else {
                    CardBadge(kind: MotifKind.of(card), size: 44)
                }
            }
            HStack(alignment: .center, spacing: 16) {
                if card.isRest {
                    Text("**\(card.targetMinutes)** min")
                    Text("**\(card.steps.count)** étapes")
                } else {
                    Text("**\(card.exercises.count)** exercices")
                    Text("**\(card.targetMinutes)** min")
                }
                Spacer(minLength: 8)
                let resuming = draftData != nil && SessionDraft.current?.cardKey == card.key
                Button { startingCard = card } label: {
                    Label(resuming ? "Reprendre" : "Commencer", systemImage: "play.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 14, weight: .regular))
            .padding(.top, 14)
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if card.isRest {
                // Carte Rest : la même eau qui ondule que dans le deck.
                // Carte Mind : l'eau ondule et monte/descend lentement (animation en boucle, toujours active).
                GentleTide(palette: card.palette)
            } else {
                CardSkin(palette: card.palette, category: card.categoryKind)
            }
        }
        .cardSurface(glow: card.palette.a, radius: 30)
    }

    private func nextMealTile(_ meal: Meal) -> some View {
        VStack(alignment: .leading) {
            Eyebrow("Prochain repas")
                .foregroundStyle(.white.opacity(0.9))
            Spacer()
            Text(meal.name)
                .font(.system(size: 19, weight: .bold))
                .lineLimit(2)
            Text("\(meal.kcal) kcal · \(meal.protein) g prot.")
                .font(.system(size: 13, weight: .regular))
        }
        .foregroundStyle(.white)
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(CardGradient(palette: meal.palette))
        .cardSurface(glow: meal.palette.a, radius: 26)
    }
}

private extension String {
    /// Première lettre en majuscule (« encore 1 200 kcal » → « Encore 1 200 kcal »).
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
