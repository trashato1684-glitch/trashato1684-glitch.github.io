import SwiftUI
import SwiftData

// MARK: - Fitness Deck

struct TrainingDeckView: View {
    @Query(sort: \Card.position) private var cards: [Card]
    @Query(sort: \SessionLog.date, order: .reverse) private var logs: [SessionLog]
    @AppStorage("trainingQueue", store: .cardeo) private var queueRaw = ""
    @AppStorage("trainingQueueWeek", store: .cardeo) private var queueWeek = ""
    @AppStorage("trainingSettled", store: .cardeo) private var settledRaw = ""
    @State private var opened: Card?
    @State private var openedLog: PlayedEntry?
    @State private var openedJoker: JokerDraw?
    private var jokers: JokerCenter { .shared }
    @Environment(\.selectedTab) private var selectedTab
    @State private var drag = DeckDragState()
    @Namespace private var zoom
    @AppStorage("pendingCardKey") private var pendingCardKey = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Le deck est à l'écran (sinon on attend d'y revenir pour ranger une carte jouée, et la montrer).
    @State private var isVisible = false
    /// Carte qui vient d'être jouée : elle garde sa couleur un instant avant de passer au gris.
    @State private var holdColorKey: String?
    /// Carte en train d'être « célébrée » (flash + rebond).
    @State private var celebrateKey: String?
    @State private var celebrations = 0
    /// Semaine complète : les cartes retrouvent leurs couleurs et s'illuminent l'une après l'autre.
    @State private var weekGlow: Set<String> = []
    /// Déjà fêtée depuis l'ouverture de l'appli (pour ne pas la rejouer à chaque passage sur l'onglet).
    @State private var weekCelebrated = ""
    /// « Dernières séances », ouvert en touchant la bande des jours.
    @State private var showHistory = false
    /// Carte en aperçu (appui long) : programme + Ouvrir / Partager.
    @State private var peekCard: Card?

    /// Les cartes du deck affiché (choisi dans « Modifier »), parmi toute la bibliothèque.
    private var deckCards: [Card] { DeckStore.shared.members(.fitness, of: cards, key: \.key) }

    var body: some View {
        let state = TrainingDeckState(cards: deckCards, logs: logs, raw: queueRaw, rawWeek: queueWeek)
        let front = state.ordered.first
        let next = state.ordered.dropFirst().first
        // Carte Joker du jour : glissée au milieu de la pile, à découvrir en faisant défiler les cartes.
        let joker = jokers.active
        let jokerSlot = joker.map { min($0.slot ?? 0, state.ordered.count) }
        let jokerOnTop = jokerSlot == 0
        let entries: [DeckEntry] = {
            var list = state.ordered.map { DeckEntry.card($0) }
            if let joker, let jokerSlot { list.insert(.joker(joker), at: jokerSlot) }
            return list
        }()
        // Le fond prend la couleur de la carte du dessus, et bascule vers la suivante quand on la repousse.
        let backdropNow: [Color] = jokerOnTop ? [Theme.lilac, Theme.cyan, Theme.magenta, Theme.sun]
                                              : (front?.palette.aurora ?? Theme.aurora)
        let backdropNext: [Color] = jokerOnTop ? (front?.palette.aurora ?? Theme.aurora)
                                               : (next?.palette.aurora ?? Theme.aurora)
        GeometryReader { geo in
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    LargeTitle(title: DeckStore.shared.title(.fitness),
                               subtitle: "\(state.playedCount)/\(deckCards.count) cartes jouées cette semaine")
                    NavigationLink { DeckEditorView() } label: { DeckGlyph() }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Decks")
                        .padding(.top, 6)
                }
                .reveal(0)

                // Semaine complète : plus de bandeau, les cartes s'illuminent l'une après l'autre (voir celebrateWeek).

                if deckCards.isEmpty {
                    Text("Ce deck est vide. Touche l'icône des decks pour y ajouter des cartes de ta bibliothèque.")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.secondary)
                }

                SwipeDeck(items: entries,
                          onOpen: { entry in
                              switch entry {
                              case .joker(let draw):
                                  openedJoker = draw
                              case .card(let card):
                                  // Carte grise : on montre les résultats enregistrés de la séance de la semaine.
                                  if state.playedOn[card.key] != nil,
                                     let log = logs.first(where: { $0.cardKey == card.key && $0.date >= Week.start() }) {
                                      openedLog = PlayedEntry(card: card, log: log)
                                  } else {
                                      opened = card
                                  }
                              }
                          },
                          onSkip: { entry in
                              switch entry {
                              case .joker(let draw):
                                  jokers.sendToBack(draw, cardCount: state.ordered.count)
                              case .card(let card):
                                  // File relue au moment du geste : plusieurs cartes peuvent être renvoyées d'affilée.
                                  queueRaw = Queue.sendToBack(card.key, in: queueWeek == Week.id()
                                                                ? Queue.load(queueRaw, keys: state.queueKeys) : state.queueKeys)
                                  queueWeek = Week.id()
                                  jokers.cardSkipped()
                              }
                          },
                          onDrag: { drag.x = $0 },
                          isCovered: opened != nil || openedLog != nil || openedJoker != nil,
                          isActive: selectedTab == .fitness,
                          onPeek: { entry in
                              if case .card(let card) = entry {
                                  withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) { peekCard = card }
                              }
                          }) { entry in
                    switch entry {
                    case .card(let card):
                        TrainingCardFace(card: card,
                                         playedOn: holdColorKey == card.key || weekGlow.contains(card.key)
                                            ? nil : state.playedOn[card.key],
                                         celebrating: celebrateKey == card.key || weekGlow.contains(card.key))
                            .cardTransitionSource(id: card.key, in: zoom)
                    case .joker(let draw):
                        JokerCardFace(draw: draw, isFront: jokerOnTop)
                            .cardTransitionSource(id: "joker", in: zoom)
                    }
                }
                // La pile se distribue à chaque arrivée sur l'écran (voir SwipeDeck).

                // La semaine, à égale distance de la pile et de la barre d'onglets.
                // La toucher ouvre les dernières séances et leurs moments forts.
                Button { showHistory = true } label: {
                    WeekStrip(cards: deckCards, logs: logs)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Voir les dernières séances")
                .padding(.top, 4)
                .reveal(2)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 22)
            // La page remplit l'écran : la pile de cartes prend toute la place entre le titre et le bas.
            .frame(height: max(geo.size.height, 660), alignment: .top)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        }
        .background(DeckBackdrop(drag: drag, current: backdropNow, upcoming: backdropNext))
        // Pages de cartes en plein écran, par-dessus la barre d'onglets : elle ne disparaît
        // et ne réapparaît plus, donc le deck ne bouge pas au retour.
        .fullScreenCover(item: $opened) { card in
            CoverPage { CardIntroView(card: card) }
                .navigationTransition(.zoom(sourceID: card.key, in: zoom))
        }
        .fullScreenCover(item: $openedJoker) { draw in
            CoverPage { JokerPage(draw: draw) }
                .navigationTransition(.zoom(sourceID: "joker", in: zoom))
        }
        // Aperçu d'une carte (appui long) : le programme et les deux actions, par-dessus le deck.
        .overlay {
            if let card = peekCard {
                CardPeekOverlay(card: card, onOpen: {
                    withAnimation(Motion.standard) { peekCard = nil }
                    opened = card
                }, onClose: {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.9)) { peekCard = nil }
                })
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .sheet(isPresented: $showHistory) {
            RecentSessionsView()
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: $openedLog) { entry in
            CoverPage { PlayedCardView(card: entry.card, log: entry.log) }
                .navigationTransition(.zoom(sourceID: entry.card.key, in: zoom))
        }
        .sensoryFeedback(Haptic.reward, trigger: celebrations)
        .onAppear {
            DeckStore.shared.sync(.fitness, keys: cards.map(\.key))
            isVisible = true
            celebrateOrSettle()
            openPendingCard()
            celebrateWeek(after: 1.1)
        }
        .onDisappear { isVisible = false }
        .onChange(of: logs.count) { _, _ in
            // Séance enregistrée pendant qu'une carte est ouverte : on attend sa fermeture pour l'animation.
            if isVisible && opened == nil && openedLog == nil { settlePlayedCards() }
        }
        // Carte refermée (page plein écran) : la carte jouée passe au gris avec son petit rebond.
        .onChange(of: opened == nil && openedLog == nil) { _, closed in
            if closed { celebrateOrSettle() }
        }
        .onChange(of: pendingCardKey) { _, _ in openPendingCard() }
        .onChange(of: cards.count) { _, _ in DeckStore.shared.sync(.fitness, keys: cards.map(\.key)) }
    }

    /// Une carte jouée passe une fois au fond de la file ; ensuite elle tourne avec les autres.
    private func settlePlayedCards() {
        let state = TrainingDeckState(cards: deckCards, logs: logs, raw: queueRaw, rawWeek: queueWeek)
        guard let update = Queue.settle(queue: state.queueKeys, done: state.playedOn,
                                        settledRaw: settledRaw, period: Week.id()) else { return }
        queueRaw = update.queue
        queueWeek = Week.id()
        settledRaw = update.settled
    }

    /// Au retour d'une séance : la carte jouée est encore devant, en couleur.
    /// Elle passe au gris avec un petit rebond, puis glisse au fond de la pile.
    private func celebrateOrSettle() {
        let state = TrainingDeckState(cards: deckCards, logs: logs, raw: queueRaw, rawWeek: queueWeek)
        let fresh = Queue.fresh(done: state.playedOn, settledRaw: settledRaw, period: Week.id())
        // Déjà en cours (fermeture de la page + retour à l'écran en même temps) : une seule animation.
        guard holdColorKey == nil, celebrateKey == nil else { return }
        guard !reduceMotion, let key = state.ordered.first?.key, fresh.contains(key) else {
            settlePlayedCards()
            return
        }
        holdColorKey = key
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(Motion.bouncy) {
                holdColorKey = nil
                celebrateKey = key
            }
            celebrations += 1
            try? await Task.sleep(for: .milliseconds(650))
            withAnimation(Motion.standard) { celebrateKey = nil }
            try? await Task.sleep(for: .milliseconds(300))
            withAnimation(Motion.gentle) { settlePlayedCards() }
            // C'était la dernière carte de la semaine : la pile entière s'illumine.
            celebrateWeek(after: 0.6)
        }
    }

    /// Semaine complète (toutes les cartes jouées) : une fois par semaine et par ouverture de l'appli,
    /// les cartes reprennent leurs couleurs et s'illuminent l'une après l'autre, du fond vers le dessus,
    /// puis repassent au gris.
    private func celebrateWeek(after delay: Double) {
        let state = TrainingDeckState(cards: deckCards, logs: logs, raw: queueRaw, rawWeek: queueWeek)
        guard !deckCards.isEmpty, state.front == nil, weekCelebrated != Week.id(), !reduceMotion else { return }
        weekCelebrated = Week.id()
        let keys = Array(state.ordered.prefix(5).map(\.key).reversed())
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            guard isVisible else { weekCelebrated = ""; return }
            for key in keys {
                withAnimation(Motion.bouncy) { _ = weekGlow.insert(key) }
                celebrations += 1
                try? await Task.sleep(for: .milliseconds(180))
            }
            try? await Task.sleep(for: .milliseconds(1300))
            withAnimation(.easeInOut(duration: 0.8)) { weekGlow.removeAll() }
        }
    }

    /// Ouvre la carte demandée par un widget.
    private func openPendingCard() {
        guard !pendingCardKey.isEmpty else { return }
        let key = pendingCardKey
        pendingCardKey = ""
        if let card = cards.first(where: { $0.key == key }) { opened = card }
    }
}

struct WeekDoneBanner: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 22))
                .foregroundStyle(Theme.positive)
                .symbolEffect(.pulse)
            VStack(alignment: .leading, spacing: 2) {
                Text("Semaine complète")
                    .font(.system(size: 17, weight: .semibold))
                Text("Les 7 cartes reviennent lundi.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondary)
            }
            Spacer()
        }
        .padding(16)
        .glassPanel()
    }
}

extension View {
    /// Pastille « Faite lundi » / « Mangé » : fond fixe (pas de verre interactif),
    /// pour qu'elle garde la même taille pendant le swipe.
    func staticPill() -> some View {
        background(Capsule().fill(.white.opacity(0.16)))
            .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.15)],
                                                           startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}

/// Pastille ronde en verre avec l'icône de l'univers de la carte.
struct CardBadge: View {
    let kind: MotifKind
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: kind.symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(.white.opacity(0.16)))
            .overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.15)],
                                                          startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}

struct TrainingCardFace: View {
    let card: Card
    let playedOn: Date?
    /// Vient d'être jouée : flash de lumière et petit rebond.
    var celebrating: Bool = false

    var body: some View {
        if card.isRest {
            // Carte Rest : une marée qui respire au rythme de la séance (voir BreathTide).
            RestCardFace(card: card, playedOn: playedOn, celebrating: celebrating)
                .overlay { celebrationFlash }
                .cardSurface(glow: playedOn != nil ? .black : card.palette.a)
                .scaleEffect(celebrating ? 1.035 : 1)
        } else {
            standardFace
        }
    }

    /// Flash de lumière quand la carte vient d'être jouée. Rien n'est posé sur la carte le reste du temps
    /// (le mode de fusion obligeait à redessiner la carte à part à chaque image, même invisible).
    @ViewBuilder
    private var celebrationFlash: some View {
        if celebrating {
            Rectangle()
                .fill(.white.opacity(0.28))
                .blendMode(.plusLighter)
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    @ViewBuilder
    private var standardFace: some View {
        let played = playedOn != nil
        let kind = MotifKind.of(card)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Eyebrow(card.categoryKind.label)
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                if let playedOn {
                    Label("Faite \(Fmt.weekday(playedOn))", systemImage: "checkmark")
                        .font(.system(size: 13, weight: .semibold))
                        .symbolEffect(.bounce, value: celebrating)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .staticPill()
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                } else {
                    CardBadge(kind: kind)
                }
            }
            Spacer(minLength: 24)
            Text(card.name)
                .font(Typo.display(Typo.large))
                .tracking(Typo.displayTracking(Typo.large))
                // Un peu d'air entre le nom et la ligne de dessous (le bas des lettres ne la frôle plus).
                .padding(.bottom, -Typo.titleTrim(Typo.large))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(card.subtitle)
                .font(Typo.subtitle)
                .opacity(0.9)
            HStack(spacing: 22) {
                if card.isRest {
                    stat("\(card.targetMinutes)", "minutes")
                    stat("\(card.steps.count)", "étapes")
                } else {
                    stat("\(card.exercises.count)", "exercices")
                    stat("\(card.targetMinutes)", "minutes")
                }
            }
            .padding(.top, 18)
            // L'objectif du jour et la dernière séance sont sur la page de la carte, pas sur la carte.
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 430)
        // Texte masqué pendant la distribution de la pile (voir SwipeDeck).
        .deckContentFade()
        .background {
            if played {
                PlayedGradient()
                    .transition(.opacity)
            } else {
                CardSkin(palette: card.palette, category: card.categoryKind)
                    .transition(.opacity)
            }
        }
        .overlay { celebrationFlash }
        .cardSurface(glow: played ? .black : card.palette.a)
        .scaleEffect(celebrating ? 1.035 : 1)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(Typo.cardMetric(24))
                .monospacedDigit()
            Text(label)
                .font(Typo.label)
                .opacity(0.85)
        }
    }
}

/// Carte jouée + la séance enregistrée, pour la navigation.
/// Élément de la pile du Fitness Deck : une carte, ou la carte Joker du jour.
enum DeckEntry: Identifiable {
    case card(Card)
    case joker(JokerDraw)

    var id: String {
        switch self {
        case .card(let card): return card.key
        case .joker(let draw): return "joker-" + draw.id
        }
    }
}

struct PlayedEntry: Hashable, Identifiable {
    let card: Card
    let log: SessionLog
    var id: PersistentIdentifier { log.persistentModelID }
}

extension View {
    /// Point de départ / d'arrivée du zoom vers une page de carte.
    /// La forme du zoom épouse exactement les coins de la carte, sans fond ni ombre ajoutés :
    /// sinon, au retour, un liseré sombre reste visible autour de la carte le temps que le zoom se termine.
    func cardTransitionSource(id: some Hashable, in namespace: Namespace.ID, radius: CGFloat = Theme.panelRadius) -> some View {
        matchedTransitionSource(id: id, in: namespace) { source in
            source
                .background(.clear)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
}

/// Page ouverte depuis un deck ou l'Accueil, en plein écran.
/// Fermeture : bouton ✕ en haut à gauche, ou glisser vers le bas.
struct CoverPage<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @ViewBuilder var content: Content

    var body: some View {
        NavigationStack {
            content
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { dismiss() } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("Fermer")
                    }
                }
        }
        // Les succès obtenus pendant la séance sont célébrés une fois la page refermée.
        .onAppear { AchievementCenter.shared.coverDepth += 1 }
        .onDisappear { AchievementCenter.shared.coverDepth = max(0, AchievementCenter.shared.coverDepth - 1) }
    }
}

/// Bande « L M M J V S D » : une seule capsule en verre, fine, sous la pile.
/// Un point de la couleur de la carte jouée chaque jour ; aujourd'hui, la lettre dans un petit rond blanc.
struct WeekStrip: View {
    let cards: [Card]
    let logs: [SessionLog]

    var body: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        HStack(spacing: 0) {
            ForEach(Array(Week.days().enumerated()), id: \.offset) { i, day in
                let log = logs.first { cal.isDate($0.date, inSameDayAs: day) }
                let color = log.flatMap { l in cards.first { $0.key == l.cardKey }?.palette.a }
                let isToday = cal.isDate(day, inSameDayAs: today)
                VStack(spacing: 4) {
                    Text(Week.letters[i])
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isToday ? Color.black : .white.opacity(0.8))
                        .frame(width: 24, height: 24)
                        .background { if isToday { Circle().fill(.white) } }
                    Circle()
                        .fill(color ?? Color.white.opacity(0.2))
                        .frame(width: 5, height: 5)
                        .shadow(color: color ?? .clear, radius: 3)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
    }
}

// MARK: - Intro d'une carte

/// Page d'une carte : on arrive directement sur la séance (programme + bouton Démarrer),
/// ou sur la méditation pour une carte Rest. Une seule page entre le deck et l'effort.
struct CardIntroView: View {
    let card: Card
    /// Vrai depuis le bouton « Commencer » de l'Accueil : la séance démarre tout de suite.
    var autoStart = false

    var body: some View {
        if card.isRest {
            RestSessionView(card: card, autoStart: autoStart)
        } else {
            SessionView(card: card, autoStart: autoStart)
        }
    }
}


// MARK: - Aperçu d'une carte (appui long)

/// Le programme d'une carte en un coup d'œil : supersets, séries, répétitions et charges
/// (ou les étapes pour une carte Mind), sur les couleurs de la carte.
struct CardProgramPreview: View {
    let card: Card

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(card.name)
                    .font(Typo.display(Typo.small))
                    .tracking(Typo.displayTracking(Typo.small))
                Text("\(card.subtitle) · \(card.targetMinutes) min")
                    .font(.system(size: 13, weight: .medium))
                    .opacity(0.8)
            }
            if card.isRest {
                // Même gabarit qu'une carte d'hypertrophie (3 supersets de 2 exercices) : un calque invisible
                // donne la hauteur, les étapes se le partagent à parts égales.
                Self.standardProgram
                    .hidden()
                    .overlay {
                        VStack(spacing: 14) {
                            ForEach(Array(card.steps.enumerated()), id: \.offset) { i, step in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("ÉTAPE \(i + 1) · \(Fmt.rest(step.seconds).uppercased())")
                                        .font(Typo.eyebrow)
                                        .tracking(1.2)
                                        .opacity(0.7)
                                    Text(step.title)
                                        .font(.system(size: 15, weight: .semibold))
                                        .lineLimit(2)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                                .background(Self.blockBackground)
                            }
                        }
                    }
            } else {
                let blocks = ProgramBlock.make(card.sortedExercises)
                ForEach(Array(blocks.enumerated()), id: \.element.id) { i, block in
                    Self.blockView(
                        eyebrow: block.isSuperset ? "SUPERSET \(i + 1) · REPOS \(Fmt.rest(block.rest).uppercased())"
                                                  : "EXERCICE \(i + 1) · REPOS \(Fmt.rest(block.rest).uppercased())",
                        rows: block.members.map { ($0.name, Self.summary($0)) })
                }
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(width: 340, alignment: .leading)
        .background {
            ZStack {
                Theme.ink
                CardSkin(palette: card.palette, category: card.categoryKind, animated: false)
                Color.black.opacity(0.25)
            }
        }
    }

    /// Un bloc du programme : l'en-tête, puis un exercice = deux lignes (le nom en entier, puis séries · répétitions · charge).
    static func blockView(eyebrow: String, rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(eyebrow)
                .font(Typo.eyebrow)
                .tracking(1.2)
                .opacity(0.7)
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.0)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(row.1)
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .opacity(0.75)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(blockBackground)
    }

    static var blockBackground: some View {
        RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous).fill(.black.opacity(0.22))
    }

    /// Le gabarit d'une carte d'hypertrophie type (3 supersets de 2 exercices), pour caler la taille des aperçus Mind.
    static var standardProgram: some View {
        VStack(spacing: 14) {
            ForEach(0..<3, id: \.self) { _ in
                blockView(eyebrow: "SUPERSET · REPOS",
                          rows: [("Exercice", "4 × 10 · 40 kg"), ("Exercice", "4 × 10 · 40 kg")])
            }
        }
    }

    /// « 4 × 8–10 · 42,5 kg »
    static func summary(_ e: Exercise) -> String {
        let sets = e.sortedSets
        guard let first = sets.first else { return "" }
        let load = first.kg > 0 ? " · \(Fmt.weight(first.kg)) kg" : ""
        return "\(sets.count) × \(first.reps)\(load)"
    }
}


/// Aperçu d'une carte par appui long, façon menu iOS : le fond se floute, le programme de la carte
/// apparaît au centre avec « Ouvrir » et « Partager » côte à côte. Toucher ailleurs pour revenir.
/// (Fait maison plutôt que le menu système, qui gênait le glissement des cartes.)
struct CardPeekOverlay: View {
    let card: Card
    let onOpen: () -> Void
    let onClose: () -> Void
    @State private var shown = false

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.25))
                .ignoresSafeArea()
                .onTapGesture { onClose() }
            VStack(spacing: 12) {
                CardProgramPreview(card: card)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous))
                    .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
                HStack(spacing: 10) {
                    peekButton("Ouvrir", symbol: "rectangle.portrait.and.arrow.right", action: onOpen)
                    if let url = ShareLinks.webURL(SharedPayload(card: card)) {
                        ShareLink(item: url,
                                  subject: Text("\(card.name) · Cardeo"),
                                  message: Text("Je te partage ma carte « \(card.name) » sur Cardeo")) {
                            peekLabel("Partager", symbol: "square.and.arrow.up")
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(width: 340)
            }
            .scaleEffect(shown ? 1 : 0.92)
            .opacity(shown ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) { shown = true } }
    }

    private func peekButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { peekLabel(title, symbol: symbol) }
            .buttonStyle(.plain)
    }

    private func peekLabel(_ title: String, symbol: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
            Text(title)
                .font(.system(size: 13, weight: .semibold))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: 58)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Theme.smallRadius))
    }
}
