import SwiftUI
import Observation

// MARK: - Points gagnés

/// Chaque fois qu'une action rapporte des points (séance, repas, succès, Joker, objectif de pas),
/// une jauge du Dayscore glisse en haut de l'écran, se remplit des points gagnés, puis s'efface.
/// Les pas font monter la note en silence : la jauge n'apparaît que le jour où l'objectif est atteint.
@MainActor
@Observable
final class DayscorePulse {
    static let shared = DayscorePulse()

    struct Event: Identifiable, Equatable {
        let id = UUID()
        var from: Int
        var to: Int
        var reasons: [String]
        var gain: Int { to - from }
        /// La jauge était déjà pleine (ou le devient) et la note dépasse 100.
        var overflows: Bool { to > 100 }
    }

    /// Jauge affichée en ce moment.
    private(set) var current: Event?
    /// Points gagnés pendant qu'une page était ouverte : montrés au retour, en une seule fois.
    private var pending: Event?

    private let store = UserDefaults.standard
    private let dayKey = "pulse.day"
    private let partsKey = "pulse.parts"

    /// Compare la note du jour avec la dernière connue et prépare la jauge s'il y a de quoi.
    /// `sessionName` : nom de la dernière carte jouée aujourd'hui (« Séance Push »).
    func observe(_ p: Dayscore.Parts, sessionName: String?) {
        let today = Self.dayID()
        let saved = store.array(forKey: partsKey) as? [Int]
        // Premier passage de la journée : on retient la note sans rien montrer.
        guard store.string(forKey: dayKey) == today, let saved, saved.count == 4 else {
            remember(p, day: today)
            return
        }
        let before = Dayscore.Parts(session: saved[0], food: saved[1], steps: saved[2], bonus: saved[3])
        remember(p, day: today)

        var reasons: [String] = []
        if p.session > before.session { reasons.append(sessionName.map { "Séance \($0)" } ?? "Séance") }
        if p.food > before.food { reasons.append("Repas") }
        if p.bonus > before.bonus { reasons.append("Succès & Joker") }
        // Pas : seulement le moment où l'objectif est atteint.
        let stepsGoal = p.steps >= Dayscore.stepsMax && before.steps < Dayscore.stepsMax
        if stepsGoal { reasons.append("Objectif de pas atteint") }
        guard !reasons.isEmpty else { return }

        // Les pas glanés en silence depuis la dernière fois ne comptent pas dans la jauge (sauf objectif atteint).
        let silentSteps = stepsGoal ? 0 : p.steps - before.steps
        let from = before.total + silentSteps
        guard p.total > from else { return }
        if var waiting = pending {
            waiting.to = p.total
            for r in reasons where !waiting.reasons.contains(r) { waiting.reasons.append(r) }
            pending = waiting
        } else {
            pending = Event(from: from, to: p.total, reasons: reasons)
        }
    }

    /// Montre la jauge en attente si l'écran est libre (aucune page de carte, succès ou bilan ouvert).
    func flush(blocked: Bool) {
        guard !blocked, current == nil, let next = pending else { return }
        pending = nil
        withAnimation(Motion.standard) { current = next }
    }

    func finish() {
        current = nil
    }

    var isShowing: Bool { current != nil }

    private func remember(_ p: Dayscore.Parts, day: String) {
        store.set(day, forKey: dayKey)
        store.set([p.session, p.food, p.steps, p.bonus], forKey: partsKey)
    }

    private static func dayID() -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }
}

// MARK: - Jauge

/// La jauge en haut de l'écran : la note monte des points gagnés, puis la jauge s'efface d'elle-même.
/// Au-delà de 100 : la jauge pleine passe à l'or, éclate en étincelles et la note continue (« 110/100 »).
struct DayscorePulseBanner: View {
    let event: DayscorePulse.Event
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var shown: Int = 0
    @State private var golden = false
    @State private var burst = false
    @State private var full = false
    @State private var sweep: CGFloat = -0.4

    private static let gold = [Color(hex: "FFE27A"), Theme.sun, Color(hex: "FF9F1C")]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Eyebrow("Dayscore")
                        .foregroundStyle(.white.opacity(0.75))
                    Text(event.reasons.joined(separator: " · "))
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 8)
                Text("+\(event.gain)")
                    .font(Typo.metric(17))
                    .foregroundStyle(golden ? Self.gold[1] : Theme.positive)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Capsule().fill(.white.opacity(0.12)))
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(shown)")
                        .font(Typo.metric(30))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(shown)))
                        .foregroundStyle(golden ? AnyShapeStyle(LinearGradient(colors: Self.gold, startPoint: .top, endPoint: .bottom))
                                                : AnyShapeStyle(.white))
                        .scaleEffect(burst ? 1.12 : 1)
                    Text("/100")
                        .font(Typo.metric(13))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            bar
        }
        .foregroundStyle(.white)
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: Theme.panelRadius))
        .overlay { if burst && !reduceMotion { Sparkles() } }
        .shadow(color: golden ? Self.gold[1].opacity(0.55) : .clear, radius: golden ? 24 : 0)
        .padding(.horizontal, Theme.margin)
        .offset(y: visible ? 0 : -160)
        .opacity(visible ? 1 : 0)
        .onTapGesture { hide() }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Dayscore \(event.to) sur 100, plus \(event.gain) points : \(event.reasons.joined(separator: ", "))")
        .sensoryFeedback(Haptic.reward, trigger: full)
        .sensoryFeedback(Haptic.reward, trigger: burst) { _, now in now }
        .task { await play() }
    }

    /// Fond de la jauge, la note d'avant en blanc, les points gagnés en couleur ; en or au-delà de 100.
    private var bar: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let base = CGFloat(min(event.from, 100)) / 100
            let now = CGFloat(min(shown, 100)) / 100
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.16))
                if golden {
                    Capsule()
                        .fill(LinearGradient(colors: Self.gold, startPoint: .leading, endPoint: .trailing))
                        // Reflet qui traverse la jauge dorée.
                        .overlay {
                            LinearGradient(colors: [.clear, .white.opacity(0.85), .clear],
                                           startPoint: .leading, endPoint: .trailing)
                                .frame(width: w * 0.3)
                                .offset(x: w * sweep)
                                .blendMode(.plusLighter)
                        }
                        .clipShape(Capsule())
                } else {
                    Capsule()
                        .fill(LinearGradient(colors: [Theme.positive.opacity(0.8), Theme.positive],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(0, w * now))
                        .shadow(color: Theme.positive.opacity(0.6), radius: 6)
                    Capsule()
                        .fill(.white)
                        .frame(width: max(0, w * base))
                }
            }
        }
        .frame(height: 10)
    }

    private func play() async {
        shown = event.from
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) { visible = true }
        try? await Task.sleep(for: .milliseconds(380))
        let fillTo = min(event.to, 100)
        withAnimation(.easeOut(duration: reduceMotion ? 0.2 : 0.9)) { shown = fillTo }
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 250 : 950))
        if fillTo == 100 && event.from < 100 { full.toggle() }
        var hold = 1.6
        if event.overflows {
            // Au-delà de 100 : la jauge pleine passe à l'or, éclate, et la note continue de monter.
            try? await Task.sleep(for: .milliseconds(150))
            withAnimation(.spring(response: 0.4, dampingFraction: 0.55)) {
                golden = true
                burst = true
            }
            withAnimation(.easeOut(duration: 0.7)) { shown = event.to }
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 0.9).delay(0.1)) { sweep = 1.2 }
            }
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { burst = false }
            hold = 2.4
        }
        try? await Task.sleep(for: .seconds(hold))
        hide()
    }

    private func hide() {
        guard visible else { return }
        withAnimation(.easeIn(duration: 0.3)) { visible = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { onFinished() }
    }
}

/// Étincelles dorées qui jaillissent du centre de la jauge.
private struct Sparkles: View {
    @State private var out = false

    var body: some View {
        ZStack {
            ForEach(0..<14, id: \.self) { i in
                let angle = Double(i) / 14 * 2 * .pi
                let distance: CGFloat = 70 + CGFloat(i % 3) * 26
                Image(systemName: i % 2 == 0 ? "sparkle" : "star.fill")
                    .font(.system(size: CGFloat(8 + (i % 4) * 3), weight: .bold))
                    .foregroundStyle(i % 3 == 0 ? Color.white : Theme.sun)
                    .offset(x: out ? cos(angle) * distance * 1.6 : 0, y: out ? sin(angle) * distance * 0.7 : 0)
                    .scaleEffect(out ? 1 : 0.2)
                    .opacity(out ? 0 : 1)
            }
        }
        .allowsHitTesting(false)
        .onAppear { withAnimation(.easeOut(duration: 0.9)) { out = true } }
    }
}
