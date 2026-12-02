import SwiftUI
import CoreHaptics

// MARK: - Rythme respiratoire

/// Rythme d'une carte Rest : inspiration, rétention, expiration, pause (en secondes).
/// Déduit du programme de la carte : « respiration carrée » → 4·4·4·4, « 4 · 7 · 8 » → 4·7·8,
/// sinon une respiration calme 4·6.
struct BreathPattern: Equatable {
    let inhale: Double
    let hold: Double
    let exhale: Double
    let rest: Double

    var cycle: Double { inhale + hold + exhale + rest }

    /// « 4·7·8 », « 4·4·4·4 », « 4·6 ».
    var label: String {
        [inhale, hold, exhale, rest].filter { $0 > 0 }.map { "\(Int($0))" }.joined(separator: "·")
    }

    static let calm = BreathPattern(inhale: 4, hold: 0, exhale: 6, rest: 0)
    static let box = BreathPattern(inhale: 4, hold: 4, exhale: 4, rest: 4)
    static let relax = BreathPattern(inhale: 4, hold: 7, exhale: 8, rest: 0)

    static func of(_ card: Card) -> BreathPattern {
        of(titles: card.steps.map { $0.title })
    }

    static func of(titles raw: [String]) -> BreathPattern {
        let titles = raw.map { $0.lowercased() }
        if titles.contains(where: { $0.contains("carrée") || $0.contains("carree") }) { return .box }
        if titles.contains(where: { $0.filter(\.isNumber).contains("478") }) { return .relax }
        return .calm
    }

    enum Phase: Equatable {
        case inhale, hold, exhale, rest

        var cue: String {
            switch self {
            case .inhale: return "Inspire"
            case .hold, .rest: return "Retiens"
            case .exhale: return "Expire"
            }
        }
    }

    struct State: Equatable {
        let phase: Phase
        /// 0 = poumons vides (marée basse), 1 = poumons pleins (marée haute).
        let fill: Double
    }

    /// Où en est la respiration au bout de `t` secondes.
    func state(at t: Double) -> State {
        let x = cycle > 0 ? t.truncatingRemainder(dividingBy: cycle) : 0
        func ease(_ k: Double) -> Double { (1 - cos(.pi * min(1, max(0, k)))) / 2 }
        if x < inhale { return State(phase: .inhale, fill: ease(x / inhale)) }
        if x < inhale + hold { return State(phase: .hold, fill: 1) }
        if x < inhale + hold + exhale { return State(phase: .exhale, fill: 1 - ease((x - inhale - hold) / exhale)) }
        return State(phase: .rest, fill: 0)
    }
}

// MARK: - Marée

/// Surface d'eau : le niveau monte à l'inspiration et redescend à l'expiration,
/// avec une très légère ondulation de surface.
struct TideShape: Shape {
    /// Part de la hauteur remplie (0…1).
    var level: Double
    /// Décalage de l'ondulation (radians).
    var wave: Double
    var amplitude: CGFloat = 6

    /// Vague et niveau animables : SwiftUI redessine la forme à chaque image pendant l'animation.
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(wave, level) }
        set { wave = newValue.first; level = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        let surface = r.maxY - r.height * level
        let steps = 32
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        for i in 0...steps {
            let k = Double(i) / Double(steps)
            // Surface légèrement bombée au centre, comme sur la maquette.
            let dome = -sin(k * .pi) * Double(amplitude) * 1.4
            let y = surface + CGFloat(sin(k * 2 * .pi + wave) * Double(amplitude) + dome)
            p.addLine(to: CGPoint(x: r.minX + r.width * k, y: y))
        }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Fond « marée » des cartes Rest et de la séance de méditation.
/// `start` nil : rythme calé sur l'horloge (toutes les cartes respirent ensemble).
/// `start` donné : la première inspiration commence à ce moment (séance).
/// `overlay` reçoit l'état de la respiration (pour afficher « Inspire / Expire » au bon moment).
struct BreathingTide<Overlay: View>: View {
    let palette: CardPalette
    let pattern: BreathPattern
    var start: Date? = nil
    var animated: Bool = true
    /// Carte déjà jouée : marée grise et immobile.
    var muted: Bool = false
    /// Niveau de l'eau poumons vides / poumons pleins.
    var low: Double = 0.2
    var high: Double = 0.8
    /// Niveau fixe (cartes du deck, Accueil, aperçu) : l'eau ne monte ni ne descend,
    /// seule la surface ondule lentement. nil = la marée suit la respiration (séance).
    var fixedLevel: Double? = nil
    /// Houle lente autour du niveau fixe (part de la hauteur) : l'eau monte et descend doucement,
    /// sans suivre la respiration. 0 = surface seule qui ondule.
    var swell: Double = 0
    /// Hauteur des vagues de surface (points).
    var waveHeight: CGFloat = 6
    @ViewBuilder var overlay: (BreathPattern.State) -> Overlay
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let still = muted || !animated || reduceMotion
        // Séance : 30 images/s pour suivre la respiration ; cartes (niveau fixe) : 20 suffisent.
        // L'horloge s'arrête quand la marée n'est pas visible et repart d'où elle en était.
        DecorativeTimeline(fps: fixedLevel == nil ? 30 : 20, animated: !still) { date, waveClock in
            let t = start.map { date.timeIntervalSince($0) } ?? date.timeIntervalSinceReferenceDate
            let breathing = fixedLevel == nil && !still
            let state = breathing ? pattern.state(at: max(0, t)) : BreathPattern.State(phase: .inhale, fill: 0.5)
            // Ondulation lente de la surface.
            let wave = (waveClock * 0.7).truncatingRemainder(dividingBy: 2 * .pi)
            let houle = swell * sin((waveClock * 0.45).truncatingRemainder(dividingBy: 2 * .pi))
            let level = fixedLevel.map { $0 + houle } ?? (low + (high - low) * state.fill)
            ZStack {
                Theme.ink.opacity(0.88)
                // Lueur au-dessus de l'eau, qui s'intensifie poumons pleins.
                RadialGradient(colors: [colors.top.opacity(0.18 + 0.22 * state.fill), .clear],
                               center: UnitPoint(x: 0.5, y: 1 - level), startRadius: 0, endRadius: 260)
                // Halo flou de la surface.
                TideShape(level: level, wave: wave, amplitude: waveHeight * 1.5)
                    .fill(colors.top.opacity(0.55))
                    .blur(radius: 22)
                // L'eau : chaude en surface, profonde en bas.
                TideShape(level: level, wave: wave, amplitude: waveHeight)
                    .fill(LinearGradient(colors: [colors.top, colors.middle, colors.deep],
                                         startPoint: .top, endPoint: .bottom))
                    .blur(radius: 1.5)
                // Reflet clair au sommet de la carte, comme les autres cartes.
                LinearGradient(colors: [.white.opacity(0.14), .clear],
                               startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.35))
                overlay(state)
            }
        }
    }

    private var colors: (top: Color, middle: Color, deep: Color) {
        if muted { return (Color(white: 0.62), Color(white: 0.42), Color(white: 0.26)) }
        return (palette.b, palette.a, palette.c)
    }
}

// MARK: - Face de carte Rest

/// Carte Rest du Fitness Deck : peu de texte, la marée respire au rythme de la séance.
struct RestCardFace: View {
    let card: Card
    let playedOn: Date?
    var celebrating: Bool = false
    var height: CGFloat = 430

    var body: some View {
        let pattern = BreathPattern.of(card)
        // Dans le deck, la marée ne respire pas : l'eau reste aux 3/4 de la carte et sa surface ondule.
        BreathingTide(palette: card.palette, pattern: pattern, muted: playedOn != nil, fixedLevel: 0.75) { _ in
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Eyebrow("\(card.categoryKind.label) · \(card.targetMinutes) min")
                        .foregroundStyle(.white.opacity(0.9))
                    Spacer()
                    if let playedOn {
                        Label("Faite \(Fmt.weekday(playedOn))", systemImage: "checkmark")
                            .font(.system(size: 13, weight: .semibold))
                            .symbolEffect(.bounce, value: celebrating)
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .staticPill()
                    } else {
                        CardBadge(kind: .breath)
                    }
                }
                Spacer()
                Text(card.name)
                    .font(Typo.display(Typo.large))
                    .tracking(Typo.displayTracking(Typo.large))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                // Durée de la séance, bien visible, comme les cartes d'effort (exercices · minutes).
                HStack(spacing: 22) {
                    stat("\(minutes)", "minutes")
                    stat("\(card.steps.count)", card.steps.count > 1 ? "étapes" : "étape")
                }
                .padding(.top, 14)
            }
            .foregroundStyle(.white)
            .padding(22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            // Texte masqué pendant la distribution de la pile (voir SwipeDeck).
            .deckContentFade()
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
    }

    /// Durée réelle de la séance : la somme de ses étapes (arrondie à la minute).
    private var minutes: Int {
        let total = card.steps.reduce(0) { $0 + $1.seconds }
        return total > 0 ? max(1, Int((Double(total) / 60).rounded())) : card.targetMinutes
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

// MARK: - Vibrations

/// Guide de respiration par vibrations, pour méditer les yeux fermés.
/// - Inspiration : une vague douce qui monte, précédée d'un petit tap.
/// - Rétention : un seul tap net, puis silence.
/// - Expiration : une vague qui s'éteint doucement.
/// - Pause poumons vides : un tap plus léger, puis silence.
/// Intensités basses et vibrations « rondes » (peu de netteté) pour ne pas sortir de la méditation.
/// Le cycle tourne en boucle, calé sur le début de la séance (comme la marée à l'écran).
@MainActor
final class BreathHaptics {
    private var engine: CHHapticEngine?
    private var player: CHHapticAdvancedPatternPlayer?
    private var pattern: BreathPattern = .calm
    private var startedAt: Date?

    private var supported: Bool { CHHapticEngine.capabilitiesForHardware().supportsHaptics }

    func start(_ pattern: BreathPattern, at start: Date) {
        self.pattern = pattern
        self.startedAt = start
        resume()
    }

    /// Relance la boucle au bon endroit du cycle (retour dans l'appli, moteur réinitialisé…).
    func resume() {
        guard supported, startedAt != nil, pattern.cycle > 0 else { return }
        do {
            if engine == nil {
                let engine = try CHHapticEngine()
                engine.playsHapticsOnly = true
                engine.isAutoShutdownEnabled = false
                engine.resetHandler = { [weak self] in
                    Task { @MainActor in self?.resume() }
                }
                self.engine = engine
            }
            try engine?.start()
            try? player?.stop(atTime: CHHapticTimeImmediate)
            guard let engine else { return }
            let player = try engine.makeAdvancedPlayer(with: CHHapticPattern(events: Self.events(for: pattern), parameters: []))
            player.loopEnabled = true
            player.loopEnd = pattern.cycle
            self.player = player
            let elapsed = max(0, Date.now.timeIntervalSince(startedAt ?? .now))
            try player.start(atTime: CHHapticTimeImmediate)
            try player.seek(toOffset: elapsed.truncatingRemainder(dividingBy: pattern.cycle))
        } catch {
            stop()
        }
    }

    /// Fin de séance : deux taps doux, puis arrêt.
    func finish() {
        guard supported, let engine else { stop(); return }
        try? player?.stop(atTime: CHHapticTimeImmediate)
        player = nil
        startedAt = nil
        let taps = [0, 0.4].map { t in
            CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.5),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2)
            ], relativeTime: t)
        }
        if let done = try? engine.makePlayer(with: CHHapticPattern(events: taps, parameters: [])) {
            try? done.start(atTime: CHHapticTimeImmediate)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard self?.startedAt == nil else { return }
            self?.engine?.stop()
            self?.engine = nil
        }
    }

    func stop() {
        try? player?.stop(atTime: CHHapticTimeImmediate)
        player = nil
        engine?.stop()
        engine = nil
        startedAt = nil
    }

    /// Un cycle de respiration en vibrations.
    static func events(for p: BreathPattern) -> [CHHapticEvent] {
        var out: [CHHapticEvent] = []
        func tap(_ t: Double, _ intensity: Float, _ sharpness: Float) {
            out.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
            ], relativeTime: t))
        }
        // Vague continue découpée en petits segments dont l'intensité suit une courbe douce.
        func wave(from start: Double, duration: Double, _ a: Float, _ b: Float) {
            guard duration > 0 else { return }
            let n = max(1, Int((duration / 0.2).rounded()))
            let d = duration / Double(n)
            for k in 0..<n {
                let x = (Double(k) + 0.5) / Double(n)
                let e = Float((1 - cos(.pi * x)) / 2)
                out.append(CHHapticEvent(eventType: .hapticContinuous, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: a + (b - a) * e),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.08)
                ], relativeTime: start + Double(k) * d, duration: d))
            }
        }
        tap(0, 0.32, 0.15)                                   // On inspire
        wave(from: 0, duration: p.inhale, 0.06, 0.38)
        var t = p.inhale
        if p.hold > 0 {
            tap(t, 0.42, 0.3)                                // On retient
            t += p.hold
        }
        wave(from: t, duration: p.exhale, 0.34, 0.03)        // On expire
        t += p.exhale
        if p.rest > 0 { tap(t, 0.26, 0.3) }                  // Poumons vides, on attend
        return out
    }
}


// MARK: - Marée douce (Accueil)

/// Eau qui ondule et monte/descend lentement, animée par SwiftUI lui-même (animation en boucle),
/// sans horloge à part : elle bouge dès qu'elle est à l'écran. Utilisée sur la carte Mind de l'Accueil.
struct GentleTide: View {
    let palette: CardPalette

    var body: some View {
        // Les vagues défilent (un tour en 8 s), l'eau monte et redescend (aller-retour en 14 s).
        // Même horloge que les autres décors : elle repart à chaque retour sur l'Accueil
        // (l'ancienne animation en boucle s'arrêtait après un changement d'onglet) et se met en pause hors écran.
        DecorativeTimeline(fps: 24) { _, clock in
            let wave = (clock * 2 * .pi / 8).truncatingRemainder(dividingBy: 2 * .pi)
            let level = 0.55 - 0.07 * cos((clock * 2 * .pi / 14).truncatingRemainder(dividingBy: 2 * .pi))
            ZStack {
                Theme.ink.opacity(0.88)
                RadialGradient(colors: [palette.b.opacity(0.28), .clear],
                               center: UnitPoint(x: 0.5, y: 0.45), startRadius: 0, endRadius: 240)
                TideShape(level: level, wave: wave, amplitude: 12)
                    .fill(palette.b.opacity(0.55))
                    .blur(radius: 20)
                TideShape(level: level, wave: wave, amplitude: 8)
                    .fill(LinearGradient(colors: [palette.b, palette.a, palette.c], startPoint: .top, endPoint: .bottom))
                    .blur(radius: 1.5)
                LinearGradient(colors: [.white.opacity(0.14), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.35))
            }
        }
    }
}
