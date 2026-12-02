import SwiftUI
import Observation

/// Vocabulaire de mouvement de Cardeo : quatre ressorts (+ un pour les grands titres),
/// réutilisés partout, comme une palette de couleurs.
enum Motion {
    /// Réponse immédiate au doigt : pressions, sélections, petits changements d'état.
    static let snappy = Animation.spring(response: 0.3, dampingFraction: 0.86)
    /// Mouvement par défaut : une carte qui revient, un bloc qui change.
    static let standard = Animation.spring(response: 0.42, dampingFraction: 0.82)
    /// Mouvement ample et calme : apparitions, fonds, réorganisation de la pile.
    static let gentle = Animation.spring(response: 0.6, dampingFraction: 0.86)
    /// Petit rebond de récompense : coche validée, carte jouée, pastille qui apparaît.
    static let bouncy = Animation.spring(response: 0.36, dampingFraction: 0.58)
    /// Entrée des grands titres et des chiffres héros.
    static let hero = Animation.spring(response: 0.75, dampingFraction: 0.8)
}

// MARK: - Économie d'énergie

/// Économie d'énergie : les animations décoratives (dégradés vivants, marées) ne se figent plus
/// (elles s'arrêtaient parfois d'elles-mêmes dès que l'iPhone chauffait, en charge par exemple) :
/// en mode économie d'énergie ou quand l'iPhone chauffe, elles ralentissent seulement à 10 images/s.
/// Elles ne se figent que si l'iPhone est brûlant (état thermique critique).
@Observable
final class PowerState {
    static let shared = PowerState()
    private(set) var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    private(set) var thermal = ProcessInfo.processInfo.thermalState

    /// Les animations décoratives peuvent tourner.
    var allowsDecorations: Bool { thermal != .critical }
    /// Les animations décoratives tournent au ralenti (10 images/s).
    var throttled: Bool { lowPower || thermal == .serious || thermal == .critical }

    private init() {
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.thermal = ProcessInfo.processInfo.thermalState
        }
    }
}

extension EnvironmentValues {
    /// Faux pour les cartes de dessous dans une pile : leurs couleurs restent figées,
    /// seule la carte du dessus s'anime (on ne voit presque rien des autres).
    @Entry var decorativeMotion: Bool = true
}

/// Une animation décorative ne tourne que si elle est à l'écran, l'appli au premier plan
/// et l'iPhone pas brûlant. Sinon elle reste figée sur sa dernière image : rien ne change à l'œil.
struct DecorativeAnimationGate: ViewModifier {
    @Binding var running: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.decorativeMotion) private var decorativeMotion
    @State private var onScreen = false

    func body(content: Content) -> some View {
        content
            .onAppear { onScreen = true; update() }
            .onDisappear { onScreen = false; update() }
            .onChange(of: scenePhase) { _, _ in update() }
            .onChange(of: PowerState.shared.allowsDecorations) { _, _ in update() }
            .onChange(of: decorativeMotion) { _, _ in update() }
    }

    private func update() {
        let value = onScreen && scenePhase != .background && decorativeMotion && PowerState.shared.allowsDecorations
        guard value != running else { return }
        // Sans animation : la reprise ne doit jamais faire un fondu entre deux images du décor.
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { running = value }
    }
}

/// Horloge des décors animés (dégradés vivants, marées) : elle avance seulement quand le décor est visible
/// et repart exactement d'où elle s'était arrêtée (pas de saut quand une carte passe au premier plan).
/// En pause, le décor est une image fixe ; à la reprise, une horloge neuve est créée,
/// ce qui garantit que l'animation repart à chaque fois (elle restait parfois figée).
struct DecorativeTimeline<Content: View>: View {
    /// Images par seconde en temps normal (10 au plus en économie d'énergie ou quand l'iPhone chauffe).
    var fps: Double = 20
    var animated: Bool = true
    /// date = l'heure réelle ; clock = l'horloge du décor, qui s'arrête pendant les pauses.
    @ViewBuilder var content: (_ date: Date, _ clock: TimeInterval) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var running = false
    @State private var pausedAt: Date? = .now
    @State private var shift: TimeInterval = 0

    private var paused: Bool { !animated || reduceMotion || !running }

    var body: some View {
        let rate = PowerState.shared.throttled ? min(fps, 10) : fps
        // Conteneur stable : ses apparitions / disparitions ne dépendent pas de la pause.
        ZStack {
            if paused {
                let frozen = pausedAt ?? .now
                content(frozen, frozen.timeIntervalSinceReferenceDate - shift)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / rate)) { ctx in
                    content(ctx.date, ctx.date.timeIntervalSinceReferenceDate - shift)
                }
            }
        }
        .modifier(DecorativeAnimationGate(running: $running))
        .onChange(of: paused) { _, isPaused in
            if isPaused {
                pausedAt = .now
            } else if let p = pausedAt {
                shift += Date.now.timeIntervalSince(p)
                pausedAt = nil
            }
        }
    }
}


// MARK: - Vibrations

/// Une seule « langue » de vibrations dans toute l'appli, toutes à puissance moyenne (5/10).
/// Chaque type d'événement a toujours la même vibration, quel que soit l'écran.
/// (Les vibrations qui guident la respiration des séances Mind gardent leur propre rythme, plus doux.)
enum Haptic {
    /// Puissance commune : 5/10.
    static let level: Double = 0.5
    /// Changer de quelque chose : carte, onglet, étape, période, page, photo dépliée.
    static let change = SensoryFeedback.impact(flexibility: .soft, intensity: level)
    /// Une action faite : série validée, repas noté, carte ouverte, charge modifiée, fin du repos.
    static let action = SensoryFeedback.impact(weight: .medium, intensity: level)
    /// Une récompense : record, défi relevé, succès, Dayscore plein ou dépassé, semaine complète.
    static let reward = SensoryFeedback.impact(weight: .heavy, intensity: level)
    /// Un signal discret : les 3 dernières secondes du repos.
    static let tick = SensoryFeedback.impact(flexibility: .rigid, intensity: level)
}
