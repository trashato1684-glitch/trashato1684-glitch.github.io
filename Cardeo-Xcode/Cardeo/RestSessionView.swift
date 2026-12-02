import SwiftUI
import UIKit
import SwiftData
import AVFoundation

/// Carte Mind : méditation guidée en plein écran.
/// Un seul parcours, qui change de nature à chaque étape : on s'installe, on suit un rythme de respiration
/// (vibrations + « Inspire / Expire »), on parcourt le corps, puis on revient doucement.
/// Une voix lit chaque consigne au bon moment (coupable), le texte s'affiche aussi : on peut fermer les yeux.
/// L'eau occupe tout l'écran et monte à l'inspiration, redescend à l'expiration.
/// En haut : le chrono en très grand et l'étape en cours.
/// En bas : la progression des étapes, la consigne de respiration en petit, et le bouton.
/// Toucher la ligne « Étape 1 sur 5 » ouvre la liste des étapes, d'où l'on peut passer l'étape en cours.
struct RestSessionView: View {
    let card: Card
    /// Démarre la méditation dès l'ouverture (bouton « Commencer » de l'Accueil).
    var autoStart = false
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var startedAt: Date?
    /// Secondes « sautées » en passant des étapes : elles avancent le déroulé sans toucher au rythme de respiration.
    @State private var skippedSeconds = 0
    @State private var finished = false
    @State private var stepChanged = 0
    @State private var showSteps = false
    /// Guide de respiration par vibrations (pour méditer sans regarder l'écran).
    @State private var haptics = BreathHaptics()
    @AppStorage("restHaptics") private var hapticsOn = true
    /// Voix qui lit les consignes.
    @State private var voice = MindVoice()
    @AppStorage("mindVoice") private var voiceOn = true
    @Environment(\.scenePhase) private var scenePhase

    /// Niveau de l'eau poumons vides / poumons pleins (part de la hauteur de l'écran).
    /// Au plus haut, la surface reste sous le chrono et l'étape en cours.
    private let low: Double = 0.16
    private let high: Double = 0.5
    /// Une fois la séance terminée, l'eau se pose ici et ondule doucement.
    private let restingLevel: Double = 0.4

    private var steps: [(title: String, seconds: Int)] { card.steps }
    private var total: Int { max(1, steps.reduce(0) { $0 + $1.seconds }) }
    private var pattern: BreathPattern { BreathPattern.of(card) }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let elapsed = progress(at: ctx.date)
            let current = stepIndex(at: elapsed)
            ZStack {
                Theme.ink.ignoresSafeArea()
                BreathingTide(palette: card.palette, pattern: pattern, start: startedAt,
                              low: low, high: high, fixedLevel: finished ? restingLevel : nil) { _ in
                    EmptyView()
                }
                .ignoresSafeArea()
                VStack(alignment: .leading, spacing: 0) {
                    header(elapsed: elapsed, current: current)
                    Spacer(minLength: 20)
                    footer(elapsed: elapsed, current: current)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, Theme.margin)
                .padding(.top, 4)
                .padding(.bottom, 8)
            }
            .onChange(of: current) { _, _ in
                stepChanged += 1
                // Les vibrations ne guident que les étapes de respiration ; ailleurs, on respire librement.
                startHaptics()
            }
            // Chaque nouvelle consigne est lue à voix haute.
            .onChange(of: MindScript.guide(steps: steps, at: elapsed, pattern: pattern).key) { _, _ in
                speakCurrent()
            }
            .onChange(of: elapsed >= total) { _, over in
                if over && startedAt != nil && !finished { complete() }
            }
        }
        // Glisser à gauche / à droite : étape suivante / précédente.
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onEnded { value in
                    let dx = value.translation.width, dy = value.translation.height
                    guard abs(dx) > 70, abs(dx) > abs(dy) * 1.5 else { return }
                    if dx < 0 { skipStep() } else { previousStep() }
                }
        )
        .onAppear {
            if autoStart && startedAt == nil { start() }
        }
        .toolbar(.hidden, for: .tabBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(Haptic.change, trigger: stepChanged)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    voiceOn.toggle()
                    if voiceOn { speakCurrent() } else { voice.stop() }
                } label: {
                    Image(systemName: voiceOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                }
                .accessibilityLabel(voiceOn ? "Couper la voix" : "Activer la voix")
                Button {
                    hapticsOn.toggle()
                    if !hapticsOn { haptics.stop() } else { startHaptics() }
                } label: {
                    Image(systemName: hapticsOn ? "iphone.radiowaves.left.and.right" : "iphone.slash")
                }
                .accessibilityLabel(hapticsOn ? "Couper les vibrations" : "Activer les vibrations")
            }
        }
        .sheet(isPresented: $showSteps) {
            stepsSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        // Retour dans l'appli : les vibrations reprennent au bon endroit du cycle.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { startHaptics() }
        }
        .onDisappear {
            haptics.stop()
            voice.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    // MARK: Haut : chrono et étape

    private func header(elapsed: Int, current: Int) -> some View {
        let left = max(0, total - elapsed)
        return VStack(alignment: .leading, spacing: 6) {
            Eyebrow(card.categoryKind.label)
                .foregroundStyle(.white.opacity(0.75))
                .reveal(0)
            Text(Fmt.clock(finished ? min(elapsed, total) : (startedAt == nil ? total : left)))
                .font(Typo.display(Typo.hero))
                .tracking(Typo.displayTracking(Typo.hero))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText(countsDown: true))
                .animation(.snappy, value: left)
                .padding(.leading, -4)
                .reveal(1)
            // Pendant la séance : la consigne du moment, en grand sous le chrono.
            // Aux étapes de respiration, « Inspire / Retiens / Expire » prend le relais une fois la consigne lue.
            Group {
                if let startedAt, !finished {
                    let guide = MindScript.guide(steps: steps, at: elapsed, pattern: pattern)
                    ZStack(alignment: .topLeading) {
                        if guide.showsBreathCue {
                            TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                                let phase = pattern.state(at: max(0, ctx.date.timeIntervalSince(startedAt))).phase
                                Text(phase.cue)
                                    .contentTransition(.opacity)
                                    .animation(.easeInOut(duration: 0.4), value: phase)
                            }
                            .transition(.opacity)
                        } else {
                            Text(guide.text)
                                .fixedSize(horizontal: false, vertical: true)
                                .id(guide.key)
                                .transition(.opacity)
                        }
                    }
                    .animation(.easeInOut(duration: 0.8), value: guide.key)
                    .animation(.easeInOut(duration: 0.8), value: guide.showsBreathCue)
                } else {
                    Text(headline(current))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(.system(size: 24, weight: .semibold))
            .tracking(-0.4)
            .reveal(2)
        }
    }

    private func headline(_ current: Int) -> String {
        if finished { return "Séance terminée.\nBelle récupération." }
        if startedAt == nil { return "Installe-toi confortablement." }
        return current < steps.count ? steps[current].title : ""
    }

    // MARK: Bas : étapes, consigne et bouton

    private func footer(elapsed: Int, current: Int) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            stepsBar(elapsed: elapsed)
            // Une seule ligne discrète : l'étape et la consigne. La toucher ouvre la liste des étapes.
            Button { showSteps = true } label: {
                HStack(spacing: 8) {
                    caption(current)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.up")
                        .font(.system(size: 12, weight: .semibold))
                        .opacity(0.7)
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Voir les étapes")
            Button {
                if finished { dismiss() }
                else if startedAt != nil { complete() }
                else { start() }
            } label: {
                Label(finished ? "Fermer" : (startedAt == nil ? "Commencer" : "Terminer"),
                      systemImage: finished ? "checkmark" : (startedAt == nil ? "play.fill" : "stop.fill"))
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .padding(.top, 4)
        }
        .reveal(3)
    }

    /// « Étape 1 sur 4 · S'installer, relâcher les épaules » pendant la séance ; le résumé avant et après.
    @ViewBuilder
    private func caption(_ current: Int) -> some View {
        if startedAt != nil, !finished {
            HStack(spacing: 0) {
                Text("Étape \(min(current + 1, steps.count)) sur \(steps.count) · ")
                Text(current < steps.count ? steps[current].title : "")
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .contentTransition(.opacity)
                    .animation(Motion.gentle, value: current)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        } else {
            Text("\(steps.count) étapes · \(Fmt.rest(total)) · rythme \(pattern.label)")
        }
    }

    /// Une barre par étape, de longueur proportionnelle à sa durée, qui se remplit pendant l'étape.
    private func stepsBar(elapsed: Int) -> some View {
        GeometryReader { geo in
            let gap: CGFloat = 5
            let usable = max(0, geo.size.width - gap * CGFloat(max(0, steps.count - 1)))
            HStack(spacing: gap) {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                    let from = stepStart(i)
                    let filled = finished ? 1 : min(1, max(0, Double(elapsed - from) / Double(max(1, step.seconds))))
                    let width = usable * CGFloat(step.seconds) / CGFloat(total)
                    Capsule()
                        .fill(.white.opacity(0.22))
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(.white)
                                .frame(width: width * CGFloat(filled))
                        }
                        .frame(width: width)
                }
            }
            .animation(.linear(duration: 1), value: elapsed)
        }
        .frame(height: 6)
    }

    // MARK: Liste des étapes

    private var stepsSheet: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let elapsed = progress(at: ctx.date)
            let current = stepIndex(at: elapsed)
            let running = startedAt != nil && !finished
            VStack(alignment: .leading, spacing: 18) {
                Text("Étapes")
                    .font(Typo.display(Typo.small))
                    .tracking(Typo.displayTracking(Typo.small))
                VStack(spacing: 0) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                        let done = finished || (running && i < current)
                        let isCurrent = running && i == current
                        HStack(spacing: 14) {
                            ZStack {
                                Circle().fill(done ? Color.white : (isCurrent ? card.palette.a : Color.white.opacity(0.1)))
                                if done {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(.black)
                                } else {
                                    Text("\(i + 1)")
                                        .font(.system(size: 13, weight: .semibold))
                                }
                            }
                            .frame(width: 30, height: 30)
                            Text(step.title)
                                .font(.system(size: 16, weight: isCurrent ? .semibold : .regular))
                                .opacity(done ? 0.5 : 1)
                            Spacer(minLength: 8)
                            Text(isCurrent ? "reste \(Fmt.clock(stepStart(i) + step.seconds - elapsed))" : Fmt.rest(step.seconds))
                                .font(.system(size: 14, weight: .regular))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(isCurrent ? 0.9 : 0.6))
                        }
                        .frame(height: 52)
                        if i < steps.count - 1 { Divider().overlay(.white.opacity(0.08)) }
                    }
                }
                if running && current < steps.count {
                    Button {
                        skipStep()
                    } label: {
                        Label(current == steps.count - 1 ? "Terminer cette étape" : "Passer à l’étape suivante",
                              systemImage: "forward.end.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, Theme.margin)
            .padding(.top, 28)
        }
        .preferredColorScheme(.dark)
    }

    // MARK: Logique

    /// Avancée dans le déroulé (en secondes), étapes passées comprises.
    private func progress(at date: Date) -> Int {
        guard let startedAt else { return 0 }
        return Int(date.timeIntervalSince(startedAt)) + skippedSeconds
    }

    private func stepStart(_ index: Int) -> Int {
        steps.prefix(index).reduce(0) { $0 + $1.seconds }
    }

    private func stepIndex(at elapsed: Int) -> Int {
        var t = 0
        for (i, s) in steps.enumerated() {
            t += s.seconds
            if elapsed < t { return i }
        }
        return steps.count
    }

    /// Passe directement au début de l'étape suivante. Le rythme de respiration (marée, vibrations)
    /// continue sans à-coup : seul le déroulé des étapes avance.
    private func skipStep() {
        let elapsed = progress(at: .now)
        let current = stepIndex(at: elapsed)
        guard startedAt != nil, !finished, current < steps.count else { return }
        let end = stepStart(current + 1)
        withAnimation(Motion.standard) { skippedSeconds += max(0, end - elapsed) }
        if current == steps.count - 1 { showSteps = false }
    }

    /// Revient au début de l'étape précédente (ou de la première).
    private func previousStep() {
        let elapsed = progress(at: .now)
        let current = stepIndex(at: elapsed)
        guard startedAt != nil, !finished else { return }
        let target = max(0, min(current, steps.count) - 1)
        withAnimation(Motion.standard) { skippedSeconds += stepStart(target) - elapsed }
    }

    private func start() {
        skippedSeconds = 0
        withAnimation(Motion.standard) { startedAt = .now }
        speakCurrent()
        // L'écran ne se met pas en veille pendant la séance : sinon les vibrations s'arrêtent.
        UIApplication.shared.isIdleTimerDisabled = true
        startHaptics()
    }

    /// Vibrations calées sur la marée, seulement pendant les étapes de respiration.
    private func startHaptics() {
        guard hapticsOn, let startedAt, !finished else { return }
        let current = stepIndex(at: progress(at: .now))
        guard current < steps.count, MindScript.Kind.of(steps[current].title) == .breath else {
            haptics.stop()
            return
        }
        haptics.start(pattern, at: startedAt)
    }

    private func speakCurrent() {
        guard voiceOn, startedAt != nil, !finished else { return }
        let guide = MindScript.guide(steps: steps, at: progress(at: .now), pattern: pattern)
        guard !guide.text.isEmpty else { return }
        voice.say(guide.text)
    }

    private func complete() {
        guard !finished, let startedAt else { return }
        // Temps réellement passé à méditer (les étapes passées ne comptent pas).
        let spent = Int(Date.now.timeIntervalSince(startedAt))
        // Moins de 30 secondes de méditation : rien n'est enregistré.
        guard spent >= 30 else {
            dismiss()
            return
        }
        showSteps = false
        if voiceOn { voice.say("C’est terminé. Prends le temps de revenir, à ton rythme.") }
        withAnimation(Motion.gentle) { finished = true }
        haptics.finish()
        UIApplication.shared.isIdleTimerDisabled = false
        let ratio = min(1, Double(spent) / Double(total))
        context.insert(SessionLog(date: .now, cardKey: card.key, cardName: card.name, volume: 0,
                                  durationSeconds: spent,
                                  setsDone: stepIndex(at: min(total, spent + skippedSeconds)), setsTotal: steps.count,
                                  score: Int((ratio * 100).rounded())))
        try? context.save()
    }
}

// MARK: - Script de la séance guidée

/// Les consignes de chaque étape, réparties sur sa durée. L'étape est reconnue à son titre :
/// on peut renommer ou ajouter des étapes, une étape inconnue reçoit des consignes générales.
enum MindScript {
    enum Kind: Equatable {
        case arrival, breath, scan, anchor, closing, other

        static func of(_ title: String) -> Kind {
            let t = title.lowercased()
            if t.contains("respir") || t.contains("souffle") { return .breath }
            if t.contains("scan") || t.contains("corps") { return .scan }
            if t.contains("retour") || t.contains("réveil") { return .closing }
            if t.contains("arriv") || t.contains("install") { return .arrival }
            if t.contains("ancrage") || t.contains("visualis") || t.contains("intention") { return .anchor }
            return .other
        }
    }

    struct Guide: Equatable {
        /// Change à chaque nouvelle consigne (c'est ce qui déclenche la voix).
        let key: String
        let text: String
        /// Étape de respiration, consigne lue depuis plus de 12 s : on affiche « Inspire / Expire ».
        let showsBreathCue: Bool
    }

    static func lines(_ kind: Kind, title: String, pattern: BreathPattern) -> [String] {
        switch kind {
        case .arrival:
            return ["Installe-toi confortablement, assis ou allongé.",
                    "Ferme les yeux si tu le souhaites.",
                    "Laisse tes épaules descendre. Desserre la mâchoire.",
                    "Sens le poids de ton corps, porté par le sol."]
        case .breath:
            let intro: String
            if pattern == .relax {
                intro = "Suis la vague : inspire sur 4 secondes, retiens sur 7, expire lentement sur 8."
            } else if pattern == .box {
                intro = "Respiration carrée : inspire sur 4, retiens sur 4, expire sur 4, attends sur 4."
            } else {
                intro = "Inspire par le nez, puis expire plus longuement par la bouche."
            }
            return [intro,
                    "Les vibrations te donnent le rythme, tu peux garder les yeux fermés.",
                    "Si ton esprit s’échappe, reviens simplement au souffle.",
                    "À chaque expiration, relâche un peu plus."]
        case .scan:
            return ["Laisse ta respiration redevenir naturelle.",
                    "Porte ton attention sur tes pieds. Observe, sans rien changer.",
                    "Remonte vers les mollets, les genoux, les cuisses.",
                    "Le bassin, le bas du dos. Laisse-les s’alourdir.",
                    "Le ventre, qui se soulève et redescend avec le souffle.",
                    "La poitrine, les épaules. Relâche ce qui est encore tendu.",
                    "Les bras, jusqu’au bout des doigts.",
                    "La nuque, le visage, le front. Tout est détendu."]
        case .anchor:
            return ["Imagine un endroit où tu te sens parfaitement bien.",
                    "Observe les couleurs, les sons, la température de l’air.",
                    "Reste là un moment, simplement.",
                    "Garde ce calme avec toi pour la suite de ta journée."]
        case .closing:
            return ["Reprends doucement conscience de la pièce autour de toi.",
                    "Bouge légèrement les doigts, les orteils.",
                    "Prends une grande inspiration. Et quand tu es prêt, ouvre les yeux."]
        case .other:
            return ["\(title).",
                    "Reste attentif à ta respiration.",
                    "Laisse passer les pensées, sans t’y accrocher."]
        }
    }

    /// La consigne à afficher et à lire au bout de `elapsed` secondes de déroulé.
    static func guide(steps: [(title: String, seconds: Int)], at elapsed: Int, pattern: BreathPattern) -> Guide {
        var start = 0
        for (i, step) in steps.enumerated() {
            if elapsed < start + step.seconds {
                let kind = Kind.of(step.title)
                let all = lines(kind, title: step.title, pattern: pattern)
                let into = max(0, elapsed - start)
                let spacing = max(1, step.seconds / max(1, all.count))
                let index = min(all.count - 1, into / spacing)
                let since = into - index * spacing
                return Guide(key: "\(i)-\(index)", text: all[index],
                             showsBreathCue: kind == .breath && since >= 12)
            }
            start += step.seconds
        }
        return Guide(key: "end", text: "", showsBreathCue: false)
    }
}

/// Voix française qui lit les consignes, calme et un peu plus lente que la normale.
/// La musique en cours baisse le temps d'une consigne, puis reprend.
@MainActor
final class MindVoice: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    /// La plus belle voix française installée (premium, puis améliorée, puis standard).
    private lazy var voice: AVSpeechSynthesisVoice? = {
        let french = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "fr-FR" }
        return french.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: "fr-FR")
    }()

    override init() {
        super.init()
        synth.delegate = self
    }

    /// Les réglages audio (AVAudioSession) peuvent bloquer un instant : ils passent sur une file à part,
    /// jamais sur le fil principal, pour que l'écran reste parfaitement fluide.
    nonisolated private static let audio = DispatchQueue(label: "cardeo.mind.audio", qos: .userInitiated)
    /// Change à chaque consigne ou arrêt : une consigne arrivée en retard n'est jamais lue.
    private var generation = 0

    func say(_ text: String) {
        generation += 1
        let ticket = generation
        Self.audio.async { [weak self] in
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try? session.setActive(true)
            Task { @MainActor in self?.speak(text, ticket: ticket) }
        }
    }

    private func speak(_ text: String, ticket: Int) {
        guard ticket == generation else { return }
        if synth.isSpeaking { synth.stopSpeaking(at: .word) }
        let u = AVSpeechUtterance(string: text)
        u.voice = voice
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.88
        u.pitchMultiplier = 0.95
        u.preUtteranceDelay = 0.3
        synth.speak(u)
    }

    func stop() {
        generation += 1
        synth.stopSpeaking(at: .immediate)
        release()
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in if !self.synth.isSpeaking { self.release() } }
    }

    /// Rend la main à la musique (qui remonte à son volume normal).
    private func release() {
        Self.audio.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
