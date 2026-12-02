import SwiftUI
import Observation

/// Pile de cartes : glisser à droite ouvre la carte, glisser à gauche l'envoie au fond de la file.
/// `onDrag` reçoit le déplacement horizontal en direct (pour colorer le fond pendant le geste).
/// La pile occupe toute la hauteur qu'on lui donne : la carte du dessus est posée en bas,
/// et jusqu'à `maxLayers` cartes dépassent derrière, en s'étalant vers le haut selon la place libre.
struct SwipeDeck<Item: Identifiable, Face: View>: View {
    let items: [Item]
    let onOpen: (Item) -> Void
    let onSkip: (Item) -> Void
    var onDrag: (CGFloat) -> Void = { _ in }
    var cardHeight: CGFloat = 430
    var maxLayers: Int = 6
    /// Vrai tant qu'une carte est ouverte par-dessus le deck (page plein écran).
    var isCovered: Bool = false
    /// Vrai quand l'onglet du deck est affiché : chaque retour sur l'onglet redistribue la pile.
    var isActive: Bool = true
    /// Appui long sur la carte du dessus (aperçu). nil = pas d'aperçu.
    var onPeek: ((Item) -> Void)? = nil
    let face: (Item) -> Face

    @State private var drag: CGSize = .zero
    @State private var armed = false
    @State private var pressed = false
    /// Compteurs qui déclenchent l'haptique : carte renvoyée au fond, carte ouverte.
    @State private var skipped = 0
    @State private var opened = 0
    /// Distribution des cartes : faux = cartes encore hors champ, en bas de l'écran.
    @State private var dealt = false
    /// Vrai quand on vient d'ouvrir une carte : au retour, pas de nouvelle distribution.
    @State private var returningFromCard = false
    /// On a quitté le deck pour un écran poussé par-dessus (éditeur…) sans changer d'onglet :
    /// la pile reste en place, et au retour l'écran revient tel quel, sans redistribution.
    @State private var leftByPush = false
    @State private var landed = 0
    @State private var peeked = 0
    /// Numéro de la dernière distribution lancée : si deux départs se suivent (apparition + retour
    /// sur l'onglet), seul le dernier va au bout, sans double animation ni double vibration.
    @State private var dealID = 0
    /// Faux pendant la distribution : les cartes de derrière n'affichent que leurs couleurs,
    /// leurs textes apparaissent une fois la pile en place.
    @State private var textShown = true
    /// Vrai pendant que la carte du dessus s'envole vers la gauche (aucun geste pris en compte).
    @State private var flying = false
    /// Carte déjà rangée au fond à l'écran, mais pas encore dans la file de l'appli : la file n'est mise à jour
    /// qu'une fois le mouvement fini, pour que rien d'autre ne se recalcule pendant l'animation.
    /// (Plusieurs à la fois si on enchaîne les cartes vite.)
    @State private var pendingBack: [Item.ID] = []

    /// Ordre affiché : celui de la file, avec les cartes en cours de retour déjà au fond (dans l'ordre du geste).
    private var displayed: [Item] {
        guard !pendingBack.isEmpty else { return items }
        let back = pendingBack.compactMap { id in items.first { $0.id == id } }
        return items.filter { item in !pendingBack.contains(item.id) } + back
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let threshold: CGFloat = 110

    init(items: [Item],
         onOpen: @escaping (Item) -> Void,
         onSkip: @escaping (Item) -> Void,
         onDrag: @escaping (CGFloat) -> Void = { _ in },
         cardHeight: CGFloat = 430,
         maxLayers: Int = 6,
         isCovered: Bool = false,
         isActive: Bool = true,
         onPeek: ((Item) -> Void)? = nil,
         @ViewBuilder face: @escaping (Item) -> Face) {
        self.items = items
        self.onOpen = onOpen
        self.onSkip = onSkip
        self.onDrag = onDrag
        self.cardHeight = cardHeight
        self.maxLayers = maxLayers
        self.isCovered = isCovered
        self.isActive = isActive
        self.onPeek = onPeek
        self.face = face
    }

    /// Hauteur minimale conseillée pour la pile (carte + un peu de cartes derrière).
    static func minHeight(cardHeight: CGFloat) -> CGFloat { cardHeight + 40 }

    var body: some View {
        GeometryReader { geo in
            let layers = max(0, min(maxLayers, items.count - 1))
            // Écart entre deux cartes : on étale la pile sur toute la place libre au-dessus.
            let free = max(0, geo.size.height - cardHeight - 6)
            let step = layers == 0 ? 0 : min(30, max(6, free / CGFloat(layers)))
            // Les cartes visibles, plus une cachée juste derrière la dernière (prête à apparaître),
            // plus la carte qui revient au fond si elle était plus loin dans la file.
            let visible: [Item] = {
                let shown = displayed
                var list = Array(shown.prefix(layers + 2))
                for item in shown.dropFirst(layers + 2) where pendingBack.contains(item.id) {
                    list.append(item)
                }
                return list
            }()
            let progress = min(1, abs(drag.width) / threshold)
            // Profondeur maximale : au-delà, une carte se range exactement derrière la dernière, cachée par elle.
            let deepest = CGFloat(max(layers, 1))
            ZStack(alignment: .bottom) {
                ForEach(Array(visible.enumerated()), id: \.element.id) { index, item in
                    let isTop = index == 0
                    // Les cartes de dessous avancent d'un cran pendant qu'on fait glisser celle du dessus.
                    let depth = isTop ? 0 : min(CGFloat(index) - progress, deepest)
                    face(item)
                        // Les cartes de derrière ne sont jamais transparentes : elles s'enfoncent dans l'ombre
                        // sous un voile noir, de plus en plus sombre vers le fond. Rien ne se voit à travers
                        // (pas de carte fantôme quand l'une passe derrière les autres), et l'iPhone n'a pas à
                        // composer chaque carte à part à chaque image, comme l'exigeait la transparence.
                        .overlay {
                            if !isTop {
                                RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous)
                                    .fill(.black.opacity(0.78 * Double(depth / deepest)))
                                    .allowsHitTesting(false)
                            }
                        }
                        // La carte du dessus garde toujours son texte ; celles de derrière l'affichent à la fin.
                        .environment(\.deckContentVisible, isTop || textShown)
                        // Seule la carte du dessus anime ses couleurs : les autres sont presque cachées.
                        .environment(\.decorativeMotion, isTop)
                        // Seules les deux cartes de devant ont une ombre : celle des autres est cachée.
                        .environment(\.cardShadowVisible, depth < 1.5)
                        .frame(height: cardHeight)
                        .scaleEffect((1 - depth * 0.035) * (isTop && pressed ? 1.02 : 1), anchor: .top)
                        .offset(y: depth * -step)
                        .offset(x: isTop ? drag.width : 0, y: isTop ? drag.height * 0.12 : 0)
                        .rotationEffect(.degrees(isTop ? Double(drag.width / 22) : 0), anchor: .bottom)
                        // Distribution : la carte du dessus se pose d’abord, puis la pile se déploie derrière elle (voir DealIn).
                        .modifier(DealIn(dealt: dealt, index: index, count: visible.count,
                                         spread: CGFloat(index) * step, reduceMotion: reduceMotion))
                        .zIndex(Double(visible.count - index))
                        .allowsHitTesting(isTop && !flying)
                        .onTapGesture {
                            opened += 1
                            returningFromCard = true
                            onOpen(item)
                        }
                        // Appui long sans bouger : aperçu. Dès que le doigt bouge, c'est un glissement.
                        .onLongPressGesture(minimumDuration: 0.45, maximumDistance: 8) {
                            guard let onPeek, drag == .zero else { return }
                            peeked += 1
                            onPeek(item)
                        }
                        .gesture(dragGesture(for: item))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
        }
        .frame(minHeight: Self.minHeight(cardHeight: cardHeight))
        .sensoryFeedback(Haptic.change, trigger: armed) { _, now in now }
        // Petit choc sourd quand la carte retombe au fond de la pile.
        .sensoryFeedback(Haptic.change, trigger: skipped)
        // Clic léger à l'ouverture.
        .sensoryFeedback(Haptic.action, trigger: opened)
        .sensoryFeedback(Haptic.action, trigger: peeked)
        // Petit choc quand la carte du dessus se pose à la fin de la distribution.
        .sensoryFeedback(Haptic.change, trigger: landed)
        .onAppear {
            if returningFromCard {
                returningFromCard = false
                dealt = true
                textShown = true
            } else if leftByPush {
                // Retour de l'éditeur : la pile n'a jamais quitté sa place, elle revient en glissant
                // avec l'écran. Les changements faits dans l'éditeur s'animent d'eux-mêmes.
                leftByPush = false
                dealID += 1
                dealt = true
                textShown = true
            } else {
                deal()
            }
        }
        // Retour sur l'onglet du deck : la pile est redistribuée, même si la vue est restée en mémoire.
        .onChange(of: isActive) { _, active in
            if active {
                // Changement d'onglet : distribution immédiate, ce n'est pas un retour d'éditeur.
                leftByPush = false
                if !returningFromCard && !isCovered { deal() }
            } else if !returningFromCard {
                var reset = Transaction()
                reset.disablesAnimations = true
                withTransaction(reset) {
                    dealt = false
                    textShown = false
                }
            }
        }
        // Carte refermée : la pile reste en place. Le drapeau est levé un peu après,
        // pour que le prochain changement d'onglet redistribue bien les cartes.
        .onChange(of: isCovered) { _, covered in
            guard !covered else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                if !isCovered {
                    returningFromCard = false
                    dealt = true
                }
            }
        }
        .onDisappear {
            // On quitte l'écran (autre onglet, éditeur…) : la pile sera redistribuée au retour.
            // Remise à zéro sans animation, pour que les cartes ne « retombent » pas pendant le changement d'écran.
            guard !returningFromCard else { return }
            // Toujours sur le même onglet : on est parti vers un écran poussé (éditeur).
            // On ne remet pas la pile à zéro : elle doit être déjà là quand l'écran revient en glissant.
            if isActive {
                leftByPush = true
                return
            }
            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) {
                dealt = false
                textShown = false
            }
        }
    }

    private func deal(after delay: Double = 0) {
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) {
            dealt = false
            textShown = reduceMotion
        }
        let count = min(items.count, maxLayers + 2)
        // Un court instant pour que l'état « hors champ » soit bien affiché avant de lancer l'animation
        // (sinon les cartes peuvent apparaître d'un coup).
        let start = 0.04 + delay
        dealID += 1
        let id = dealID
        DispatchQueue.main.asyncAfter(deadline: .now() + start) {
            guard id == dealID else { return }
            dealt = true
        }
        guard !reduceMotion else { return }
        // 1. La carte du dessus se pose : petit choc.
        DispatchQueue.main.asyncAfter(deadline: .now() + start + DealIn.topLanding) {
            guard id == dealID else { return }
            landed += 1
        }
        // 2. Une fois l'éventail ouvert, les textes des cartes de derrière apparaissent ensemble.
        DispatchQueue.main.asyncAfter(deadline: .now() + start + DealIn.fanSettled(count: count)) {
            guard id == dealID else { return }
            withAnimation(.easeOut(duration: 0.35)) { textShown = true }
        }
    }

    private func dragGesture(for item: Item) -> some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                guard !flying else { return }
                // On reprend une carte pendant que la précédente revient encore au fond :
                // la file de l'appli est mise à jour tout de suite (l'ordre affiché est déjà le bon).
                if !pendingBack.isEmpty { commitPending() }
                if !pressed { withAnimation(Motion.snappy) { pressed = true } }
                drag = value.translation
                armed = abs(value.translation.width) > threshold
                onDrag(value.translation.width)
            }
            .onEnded { value in
                guard !flying else { return }
                let dx = value.translation.width + value.predictedEndTranslation.width * 0.15
                armed = false
                withAnimation(Motion.snappy) { pressed = false }
                if dx > threshold {
                    withAnimation(Motion.standard) { drag = .zero }
                    onDrag(0)
                    opened += 1
                    returningFromCard = true
                    onOpen(item)
                } else if dx < -threshold {
                    fling(item, value: value)
                } else {
                    withAnimation(Motion.bouncy) { drag = .zero }
                    onDrag(0)
                }
            }
    }

    /// Carte renvoyée au fond, en un seul mouvement continu, sans temps mort :
    /// 1. elle part sur le côté à la vitesse du doigt, juste assez pour sortir de la pile ;
    /// 2. aussitôt, elle passe derrière les autres et revient se glisser au fond, en rapetissant et en s'assombrissant
    ///    comme les cartes du fond (le mouvement continue, il ne repart pas de zéro).
    /// Les cartes de derrière ont déjà avancé d'un cran pendant le geste : la pile est réordonnée sans rien faire bouger.
    private func fling(_ item: Item, value: DragGesture.Value) {
        flying = true
        // Presque à côté de la pile, sans quitter tout à fait l'écran : on ne la perd jamais de vue.
        let target = CGSize(width: -330, height: value.translation.height + value.velocity.height * 0.05)
        let distance = target.width - drag.width
        // Vitesse de départ = vitesse du doigt (exprimée en part de la distance qui reste à parcourir).
        let velocity = distance < 0 ? max(0, min(25, value.velocity.width / distance)) : 0
        // Le fond passe tout de suite aux couleurs de la carte suivante (et les garde jusqu'à la fin).
        onDrag(target.width)
        withAnimation(.interpolatingSpring(duration: 0.3, bounce: 0, initialVelocity: velocity)) {
            drag = target
        }
        // Avant même que la carte ne s'arrête, elle passe derrière la pile et repart vers le fond :
        // le ressort reprend le mouvement en cours avec sa vitesse, la carte décrit une seule courbe, sans arrêt.
        // En revenant, elle se redresse, rapetisse et s'enfonce dans l'ombre jusqu'à sa place au fond,
        // avec un léger rebond à l'arrivée.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            skipped += 1
            withAnimation(.spring(duration: 0.55, bounce: 0.1)) {
                pendingBack.append(item.id)
                drag = .zero
                // La carte suivante est déjà prête à être prise : on peut enchaîner sans attendre la fin du retour.
                flying = false
            } completion: {
                // Mouvement fini : la file de l'appli est mise à jour. L'ordre est déjà celui affiché,
                // rien ne bouge. Le fond retrouve son intensité normale (sauf si une carte est déjà en main).
                if pendingBack.contains(item.id) { commitPending() }
                if drag == .zero { onDrag(0) }
            }
        }
    }

    /// Range dans la file de l'appli les cartes déjà renvoyées au fond à l'écran, dans l'ordre des gestes.
    /// Sans animation : l'ordre affiché ne change pas.
    private func commitPending() {
        let ids = pendingBack
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            for id in ids {
                if let item = items.first(where: { $0.id == id }) { onSkip(item) }
            }
            pendingBack.removeAll()
        }
    }
}

/// Entrée de la pile en deux temps, pour que l'œil n'ait qu'une chose à lire à la fois.
/// 1. La carte du dessus monte seule et se pose, avec un très léger amorti.
/// 2. Les cartes de derrière sortent de sous elle et se déploient vers le haut, de la plus proche
///    à la plus lointaine, comme un éventail : chaque carte apparaît au-dessus de la précédente
///    et ne recouvre jamais rien. Pendant ce temps elles ne montrent que leurs couleurs
///    (voir `deckContentVisible`), leurs textes apparaissent une fois la pile en place.
struct DealIn: ViewModifier {
    let dealt: Bool
    let index: Int
    let count: Int
    /// Hauteur dont la carte dépasse au-dessus de la carte du dessus, une fois en place.
    let spread: CGFloat
    let reduceMotion: Bool

    /// La carte du dessus est posée (environ) au bout de ce temps.
    static let topLanding: Double = 0.38
    /// Hauteur dont monte la carte du dessus.
    private static let rise: CGFloat = 44
    /// Départ de l'éventail : presque en même temps que la carte du dessus, pour un seul mouvement continu.
    private static let fanStart: Double = 0.07
    /// Durée maximale de la cascade de l'éventail.
    private static let fanCascade: Double = 0.24
    private static let maxStagger: Double = 0.045

    private static func stagger(count: Int) -> Double {
        let behind = count - 1
        guard behind > 1 else { return 0 }
        return min(maxStagger, fanCascade / Double(behind - 1))
    }

    static func delay(index: Int, count: Int) -> Double {
        guard index > 0 else { return 0 }
        return fanStart + Double(index - 1) * stagger(count: count)
    }

    /// Moment où la dernière carte de l'éventail est quasiment en place.
    static func fanSettled(count: Int) -> Double {
        guard count > 1 else { return topLanding }
        return delay(index: count - 1, count: count) + 0.32
    }

    func body(content: Content) -> some View {
        let out = !dealt && !reduceMotion
        let isTop = index == 0
        let settle: Animation = isTop
            ? Animation.spring(duration: 0.55, bounce: 0.12)
            : Animation.spring(duration: 0.5, bounce: 0)
        let animation: Animation = reduceMotion
            ? Animation.easeOut(duration: 0.25)
            : settle.delay(Self.delay(index: index, count: count))
        // Carte du dessus : monte de 44 pt. Cartes de derrière : partent cachées derrière elle
        // et montent avec elle, puis continuent jusqu'à leur place (pas d'arrêt entre les deux).
        let startOffset: CGFloat = isTop ? Self.rise : spread + Self.rise
        let startScale: CGFloat = isTop ? 0.95 : 0.97
        content
            .offset(y: out ? startOffset : 0)
            .scaleEffect(out ? startScale : 1, anchor: .bottom)
            .opacity(dealt ? 1 : 0)
            .animation(animation, value: dealt)
    }
}

/// Permet à une face de carte de masquer son texte pendant la distribution de la pile.
extension EnvironmentValues {
    @Entry var deckContentVisible: Bool = true
}

/// À poser sur le contenu (textes) d'une face de carte, avant son fond :
/// le texte s'efface pendant la distribution, les couleurs restent.
struct DeckContentFade: ViewModifier {
    @Environment(\.deckContentVisible) private var visible

    func body(content: Content) -> some View {
        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : 6)
    }
}

extension View {
    func deckContentFade() -> some View { modifier(DeckContentFade()) }
}


// MARK: - Fond des decks

/// Position du glissement de la carte du dessus. Isolée dans un objet observé par le seul fond :
/// pendant le geste, seul le fond se redessine (et non tout l'écran du deck, à chaque image).
@Observable
final class DeckDragState {
    var x: CGFloat = 0
}

/// Fond d'un deck : les couleurs de la carte du dessus, qui basculent vers la suivante
/// quand on la repousse, et s'intensifient pendant le geste.
struct DeckBackdrop: View {
    let drag: DeckDragState
    /// Couleurs de la carte du dessus.
    let current: [Color]
    /// Couleurs de la carte suivante (montrées dès que la carte est assez repoussée).
    let upcoming: [Color]

    var body: some View {
        AuroraBackground(colors: drag.x < -70 ? upcoming : current,
                         glow: 1 + Double(min(abs(drag.x), 160) / 400), intensity: 0.45)
            // Carte relâchée : l'intensité redescend en douceur (au lieu de retomber d'un coup).
            .animation(.easeOut(duration: 0.4), value: drag.x == 0)
    }
}
