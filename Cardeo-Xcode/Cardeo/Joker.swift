import SwiftUI
import Observation
import UserNotifications
import UIKit

// MARK: - Défis

struct JokerChallenge: Identifiable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    /// Points ajoutés au Dayscore quand le défi est relevé.
    let bonus: Int
}

enum Jokers {
    static let all: [JokerChallenge] = [
        JokerChallenge(id: "pushups", title: "100 pompes", detail: "100 pompes dans la journée, en autant de séries que tu veux.",
                       symbol: "figure.strengthtraining.functional", bonus: 8),
        JokerChallenge(id: "eveningWalk", title: "Marche du soir", detail: "15 min de marche après le dîner.",
                       symbol: "figure.walk", bonus: 5),
        JokerChallenge(id: "plank", title: "Gainage", detail: "3 min de gainage cumulées dans la journée.",
                       symbol: "figure.core.training", bonus: 6),
        JokerChallenge(id: "stairs", title: "Escaliers", detail: "Prends tous les escaliers que tu croises aujourd’hui, aucun ascenseur.",
                       symbol: "figure.stairs", bonus: 5),
        JokerChallenge(id: "squats", title: "50 squats", detail: "50 squats au poids du corps dans la journée.",
                       symbol: "figure.cross.training", bonus: 6),
        JokerChallenge(id: "water", title: "Hydratation", detail: "Bois 2 litres d’eau aujourd’hui.",
                       symbol: "drop.fill", bonus: 5),
        JokerChallenge(id: "noSugar", title: "Zéro sucre", detail: "Aucun sucre ajouté de toute la journée.",
                       symbol: "leaf.fill", bonus: 7),
        JokerChallenge(id: "stretch", title: "Étirements", detail: "10 min d’étirements avant de dormir.",
                       symbol: "figure.flexibility", bonus: 5),
        JokerChallenge(id: "sprints", title: "Sprints", detail: "5 sprints de 20 secondes, où tu veux.",
                       symbol: "hare.fill", bonus: 7),
        JokerChallenge(id: "extraSteps", title: "+2 000 pas", detail: "Dépasse ton objectif de pas de 2 000 aujourd’hui.",
                       symbol: "shoeprints.fill", bonus: 6),
        JokerChallenge(id: "coldShower", title: "Douche froide", detail: "30 secondes d’eau froide à la fin de ta douche.",
                       symbol: "snowflake", bonus: 6),
        JokerChallenge(id: "offline", title: "Déconnexion", detail: "Aucun écran la dernière heure avant de dormir.",
                       symbol: "moon.zzz.fill", bonus: 6),
        JokerChallenge(id: "burpees", title: "30 burpees", detail: "30 burpees dans la journée.",
                       symbol: "flame.fill", bonus: 8)
    ]

    static func find(_ id: String) -> JokerChallenge? { all.first { $0.id == id } }
}

/// Une apparition de carte Joker : un défi, un moment d'apparition, valable jusqu'à minuit.
struct JokerDraw: Codable, Identifiable, Equatable {
    let id: String
    let challengeID: String
    let appearsAt: Date
    var done: Date?
    /// Défi refusé : la carte disparaît, sans bonus.
    var declined: Date?
    /// Place dans la pile (0 = dessus). Tirée au hasard au milieu des cartes, pour la découvrir en les faisant défiler.
    var slot: Int?
    /// Joker demandé depuis les Réglages : il s'ajoute aux tirages de la semaine, même un jour déjà joué.
    var forced: Bool? = nil

    var challenge: JokerChallenge? { Jokers.find(challengeID) }
    /// Minuit le soir de l'apparition.
    var expiresAt: Date {
        let cal = Calendar.current
        return cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: appearsAt)) ?? appearsAt
    }
}

// MARK: - Centre des Jokers

/// Tire au sort 2 ou 3 cartes Joker par semaine, à un jour et une heure aléatoires (entre 9 h et 20 h),
/// programme une notification pour chacune, et garde le compte des défis relevés.
@MainActor
@Observable
final class JokerCenter {
    static let shared = JokerCenter()

    private struct WeekPlan: Codable {
        var week: String
        var draws: [JokerDraw]
    }

    private var plan = WeekPlan(week: "", draws: [])
    /// Nombre total de défis Joker relevés (succès « Joker »).
    private(set) var completed = 0
    /// Dates des défis relevés (pour le récap de la semaine).
    private(set) var history: [Date] = []
    /// Change à chaque relecture : les vues qui lisent `active` se mettent à jour.
    private(set) var now = Date.now

    private let planKey = "jokerPlan"
    private let completedKey = "jokerCompleted"
    private let historyKey = "jokerHistory"
    private var wakeUp: DispatchWorkItem?

    private init() {
        let d = UserDefaults.cardeo
        if let data = d.data(forKey: planKey), let saved = try? JSONDecoder().decode(WeekPlan.self, from: data) {
            plan = saved
            // Plans enregistrés par d'anciennes versions : au plus un Joker par jour et 3 par semaine.
            let cleaned = Self.onePerDay(saved.draws)
            if cleaned.count != saved.draws.count {
                plan.draws = cleaned
                save()
                scheduleNotifications()
            }
        }
        completed = d.integer(forKey: completedKey)
        history = (d.array(forKey: historyKey) as? [Double] ?? []).map { Date(timeIntervalSince1970: $0) }
    }

    /// Joker visible en ce moment (apparu aujourd'hui, pas encore relevé, avant minuit).
    /// Un seul par jour : une fois relevé ou refusé, plus aucun Joker avant le prochain jour tiré au sort.
    var active: JokerDraw? {
        let cal = Calendar.current
        let today = now
        let resolvedToday = plan.draws.contains { d in
            guard let resolved = d.done ?? d.declined else { return false }
            return cal.isDate(resolved, inSameDayAs: today)
        }
        return plan.draws
            .filter { $0.done == nil && $0.declined == nil && $0.appearsAt <= now && now < $0.expiresAt }
            // Un jour où un Joker a déjà été joué, seul un Joker demandé dans les Réglages peut apparaître.
            .filter { !resolvedToday || $0.forced == true }
            .max { $0.appearsAt < $1.appearsAt }
    }

    /// Joker relevé aujourd'hui (pour l'afficher comme terminé).
    var doneToday: JokerDraw? {
        plan.draws.first { d in d.done.map { Calendar.current.isDateInToday($0) } ?? false }
    }

    /// À appeler au lancement et à chaque retour dans l'appli.
    func refresh() {
        now = .now
        if plan.week != Week.id() { drawWeek() }
        scheduleWakeUp()
    }

    /// Historique remis à zéro : défis relevés et succès « Joker » repartent de 0.
    func resetHistory() {
        completed = 0
        history = []
        UserDefaults.cardeo.removeObject(forKey: completedKey)
        UserDefaults.cardeo.removeObject(forKey: historyKey)
        now = .now
    }

    func complete(_ draw: JokerDraw) {
        guard let i = plan.draws.firstIndex(where: { $0.id == draw.id }), plan.draws[i].done == nil else { return }
        plan.draws[i].done = .now
        completed += 1
        history.append(.now)
        UserDefaults.cardeo.set(completed, forKey: completedKey)
        UserDefaults.cardeo.set(history.map(\.timeIntervalSince1970), forKey: historyKey)
        if let c = draw.challenge { Dayscore.addAchievementBonus(c.bonus, on: .now) }
        save()
        now = .now
    }

    /// Défi refusé : la carte disparaît jusqu'au prochain Joker.
    func decline(_ draw: JokerDraw) {
        guard let i = plan.draws.firstIndex(where: { $0.id == draw.id }), plan.draws[i].done == nil else { return }
        plan.draws[i].declined = .now
        save()
        now = .now
    }

    /// Swipe à gauche sur le Joker : il passe tout au fond, derrière les `cardCount` cartes.
    func sendToBack(_ draw: JokerDraw, cardCount: Int) {
        guard let i = plan.draws.firstIndex(where: { $0.id == draw.id }) else { return }
        plan.draws[i].slot = cardCount
        save()
        now = .now
    }

    /// Une carte de devant est renvoyée au fond : le Joker remonte d'une place.
    func cardSkipped() {
        guard let draw = active, let i = plan.draws.firstIndex(where: { $0.id == draw.id }) else { return }
        let slot = plan.draws[i].slot ?? 0
        guard slot > 0 else { return }
        plan.draws[i].slot = slot - 1
        save()
        now = .now
    }

    private static func content(for c: JokerChallenge) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Une carte Joker est apparue 🃏"
        content.body = "\(c.title) : à relever avant minuit · +\(c.bonus) pts au Dayscore."
        content.sound = .default
        return content
    }

    // MARK: Tirage

    private func drawWeek() {
        let cal = Calendar.current
        let start = Date.now
        let today = cal.startOfDay(for: start)
        let days = Week.days().filter { cal.startOfDay(for: $0) >= today }
        var draws: [JokerDraw] = []
        if !days.isEmpty {
            let count = min(days.count, Int.random(in: 2...3))
            let challenges = Jokers.all.shuffled()
            for (i, day) in days.shuffled().prefix(count).enumerated() {
                var date = cal.date(bySettingHour: Int.random(in: 9...19), minute: Int.random(in: 0...59), second: 0, of: day) ?? day
                if date <= start {
                    // Aujourd'hui, l'heure tirée est déjà passée : il apparaîtra un peu plus tard (avant 22 h).
                    let later = start.addingTimeInterval(Double.random(in: 15 * 60...3 * 3600))
                    guard cal.isDate(later, inSameDayAs: start), cal.component(.hour, from: later) < 22 else { continue }
                    date = later
                }
                draws.append(JokerDraw(id: UUID().uuidString, challengeID: challenges[i % challenges.count].id,
                                       appearsAt: date, slot: Int.random(in: 2...4)))
            }
        }
        plan = WeekPlan(week: Week.id(), draws: draws)
        save()
        scheduleNotifications()
    }

    /// Garde au plus un Joker par jour (de préférence celui déjà relevé ou refusé), et 3 par semaine.
    private static func onePerDay(_ draws: [JokerDraw]) -> [JokerDraw] {
        let cal = Calendar.current
        let forced = draws.filter { $0.forced == true }
        let byDay = Dictionary(grouping: draws.filter { $0.forced != true }) { cal.startOfDay(for: $0.appearsAt) }
        let kept = byDay.values.compactMap { day in
            day.first { $0.done != nil || $0.declined != nil } ?? day.min { $0.appearsAt < $1.appearsAt }
        }
        return (Array(kept.sorted { $0.appearsAt < $1.appearsAt }.prefix(3)) + forced)
            .sorted { $0.appearsAt < $1.appearsAt }
    }

    /// Fait apparaître un Joker tout de suite, sur le dessus du Fitness Deck (depuis les Réglages).
    /// Un défi pas encore tiré cette semaine si possible ; valable jusqu'à minuit comme les autres.
    func forceDraw() {
        if plan.week != Week.id() { drawWeek() }
        // Le Joker encore visible est remplacé par le nouveau.
        if let current = active, let i = plan.draws.firstIndex(where: { $0.id == current.id }) {
            plan.draws.remove(at: i)
        }
        let used = Set(plan.draws.map(\.challengeID))
        let challenge = Jokers.all.filter { !used.contains($0.id) }.randomElement() ?? Jokers.all.randomElement()!
        plan.draws.append(JokerDraw(id: UUID().uuidString, challengeID: challenge.id,
                                    appearsAt: .now.addingTimeInterval(-1), slot: 0, forced: true))
        save()
        now = .now
        scheduleWakeUp()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(plan) {
            UserDefaults.cardeo.set(data, forKey: planKey)
        }
    }

    /// Une notification au moment où chaque Joker apparaît.
    private func scheduleNotifications() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        center.removePendingNotificationRequests(withIdentifiers: (0..<8).map { "cardeo.joker.\($0)" })
        for (i, draw) in plan.draws.enumerated() where draw.appearsAt > .now {
            guard let c = draw.challenge else { continue }
            // Secondes comprises : sans elles, une apparition dans la minute en cours ne sonnerait jamais.
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: draw.appearsAt)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            center.add(UNNotificationRequest(identifier: "cardeo.joker.\(i)", content: Self.content(for: c), trigger: trigger))
        }
    }

    /// Si un Joker doit apparaître ou expirer pendant que l'appli est ouverte, on se remet à jour à ce moment-là.
    private func scheduleWakeUp() {
        wakeUp?.cancel()
        let upcoming = plan.draws.flatMap { [$0.appearsAt, $0.expiresAt] }.filter { $0 > .now }.min()
        guard let next = upcoming, next.timeIntervalSinceNow < 24 * 3600 else { return }
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.refresh() }
        }
        wakeUp = item
        DispatchQueue.main.asyncAfter(deadline: .now() + next.timeIntervalSinceNow + 1, execute: item)
    }
}

// MARK: - Holographique

/// Fond holographique de la carte Joker : des couleurs nacrées qui se mélangent lentement.
/// Même moteur que les autres cartes (dégradé maillé), sans flou recalculé à chaque image.
struct HoloBackground: View {
    var animated = true
    private static let colors: [Color] = [
        Theme.cyan, Theme.lilac, Theme.magenta,
        Color(hex: "7CFFCB"), Theme.lilac, Theme.sun,
        Theme.magenta, Theme.cyan, Theme.lilac
    ]

    var body: some View {
        ZStack {
            Theme.ink
            LivingGradient(colors: Self.colors, speed: 3, amplitude: 0.32, animated: animated)
                .opacity(0.9)
            // Voile nacré très doux, fixe.
            LinearGradient(colors: [.white.opacity(0.0), .white.opacity(0.12), .white.opacity(0.0)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

// MARK: - Face de carte

/// Carte Joker dans le Fitness Deck.
/// Elle arrive face cachée : quand elle passe sur le dessus de la pile, elle se retourne,
/// puis un reflet holographique la balaie une fois. Une seule fois par Joker.
struct JokerCardFace: View {
    let draw: JokerDraw
    var height: CGFloat = 430
    /// Vrai quand la carte est sur le dessus de la pile.
    var isFront: Bool = false
    @AppStorage("jokerRevealedID", store: .cardeo) private var revealedID = ""
    @State private var angle: Double = 0
    @State private var sweep: CGFloat = -1.4
    @State private var prepared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        front
            .modifier(CardFlip(angle: angle, back: back))
            .overlay {
                // Reflet qui traverse la carte, de gauche à droite.
                GeometryReader { g in
                    LinearGradient(colors: [.clear, .white.opacity(0.55), .clear],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: g.size.width * 0.45)
                        .rotationEffect(.degrees(18))
                        .offset(x: sweep * g.size.width)
                        .blendMode(.plusLighter)
                }
                .clipShape(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous))
                .allowsHitTesting(false)
            }
            .onAppear {
                guard !prepared else { return }
                prepared = true
                // Pas encore découvert : face cachée jusqu'à son arrivée sur le dessus.
                if revealedID != draw.id && !reduceMotion { angle = 180 }
                reveal()
            }
            .onChange(of: isFront) { _, _ in reveal() }
            .sensoryFeedback(Haptic.change, trigger: revealedID == draw.id)
    }

    private func reveal() {
        guard isFront, revealedID != draw.id else { return }
        revealedID = draw.id
        guard !reduceMotion else { angle = 0; return }
        Task { @MainActor in
            // Laisse la pile se poser avant de retourner la carte.
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(.spring(response: 0.85, dampingFraction: 0.72)) { angle = 0 }
            try? await Task.sleep(for: .milliseconds(550))
            withAnimation(.easeInOut(duration: 0.9)) { sweep = 1.4 }
        }
    }

    private var front: some View {
        let c = draw.challenge
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Eyebrow("Carte Joker")
                    .foregroundStyle(.white.opacity(0.95))
                Spacer()
                JokerBadge()
            }
            Spacer(minLength: 24)
            Text("Joker")
                .font(Typo.display(Typo.large))
                .tracking(Typo.displayTracking(Typo.large))
                // Un peu d'air entre le nom et la ligne de dessous (le bas des lettres ne la frôle plus).
                .padding(.bottom, -Typo.titleTrim(Typo.large))
            Text(c?.title ?? "")
                .font(.system(size: 22, weight: .semibold))
            HStack(spacing: 8) {
                Label("+\(c?.bonus ?? 0) pts", systemImage: "sparkles")
                Text("·")
                JokerCountdown(until: draw.expiresAt)
            }
            .font(.system(size: 14, weight: .medium))
            .opacity(0.9)
            .padding(.top, 14)
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: height)
        .deckContentFade()
        .background(HoloBackground())
        .cardSurface(glow: Theme.lilac)
    }

    /// Dos de la carte : l'holographique et le bonnet de bouffon, sans rien dévoiler du défi.
    private var back: some View {
        ZStack {
            HoloBackground(animated: false)
            JokerBadge(size: 96)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .cardSurface(glow: Theme.lilac)
    }
}

/// Retournement d'une carte : on voit le dos au-delà de 90°, la face en deçà.
struct CardFlip<Back: View>: ViewModifier, Animatable {
    var angle: Double
    let back: Back

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        ZStack {
            content.opacity(angle < 90 ? 1 : 0)
            back
                .opacity(angle < 90 ? 0 : 1)
                // Le dos est retourné une fois de plus pour ne pas apparaître en miroir.
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
    }
}

// MARK: - Page du Joker

struct JokerPage: View {
    let draw: JokerDraw
    @Environment(\.dismiss) private var dismiss
    @State private var shareImage: Image?
    private var center: JokerCenter { .shared }

    var body: some View {
        let c = draw.challenge
        let done = center.doneToday?.id == draw.id || draw.done != nil
        ZStack {
            HoloBackground().ignoresSafeArea()
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 10) {
                Eyebrow(done ? "Carte Joker · défi relevé" : "Carte Joker")
                    .foregroundStyle(.white.opacity(0.9))
                    .reveal(0)
                Text(c?.title ?? "Joker")
                    .font(Typo.display(Typo.large))
                    .tracking(Typo.displayTracking(Typo.large))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .reveal(1)
                Text(c?.detail ?? "")
                    .font(.system(size: 20, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
                    .reveal(2)
                Spacer()
                Group {
                    if done {
                        Text("+\(c?.bonus ?? 0) pts ajoutés à ton Dayscore")
                    } else {
                        HStack(spacing: 6) {
                            Text("+\(c?.bonus ?? 0) pts · il reste")
                            JokerCountdown(until: draw.expiresAt)
                        }
                    }
                }
                .font(.system(size: 15, weight: .semibold))
                .reveal(3)
                // Deux boutons de même taille, côte à côte : Refuser à gauche, Défi relevé à droite.
                // Le partage est en haut à droite, sur la ligne du ✕.
                HStack(spacing: 10) {
                    if done {
                        jokerButton(Label("Fermer", systemImage: "checkmark")) { dismiss() }
                    } else {
                        // Refuser : la carte disparaît jusqu'au prochain Joker.
                        jokerButton(Text("Refuser")) {
                            center.decline(draw)
                            dismiss()
                        }
                        jokerButton(Label("Défi relevé", systemImage: "checkmark.seal.fill")) {
                            center.complete(draw)
                            dismiss()
                        }
                    }
                }
                .reveal(4)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, Theme.margin)
            .padding(.top, 8)
            .padding(.bottom, 8)
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let shareImage {
                    ShareLink(item: shareImage, preview: SharePreview("Défi Joker · Cardeo", image: shareImage)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Défier un ami")
                }
            }
        }
        .sensoryFeedback(Haptic.reward, trigger: done)
        .task { shareImage = Self.renderShare(draw) }
    }

    /// Bouton en verre de la page Joker : tous de la même hauteur, le texte sur une seule ligne.
    private func jokerButton(_ label: some View, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            label
                .font(.system(size: 17, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
    }

    /// Image de défi à partager : « Je relève le défi Joker… À toi ! ».
    @MainActor
    static func renderShare(_ draw: JokerDraw) -> Image? {
        guard let c = draw.challenge else { return nil }
        let card = VStack(alignment: .leading, spacing: 12) {
            Text("CARDEO")
                .font(Typo.display(18))
                .tracking(4)
                .opacity(0.85)
            Spacer()
            Text("CARTE JOKER")
                .font(.system(size: 13, weight: .semibold))
                .tracking(2.4)
                .opacity(0.85)
            Text(c.title)
                .font(Typo.display(52))
                .lineLimit(2)
                .minimumScaleFactor(0.6)
            Text(c.detail)
                .font(.system(size: 18, weight: .medium))
            Text("Je relève le défi. À toi !")
                .font(.system(size: 18, weight: .semibold))
                .padding(.top, 10)
            Spacer()
        }
        .foregroundStyle(.white)
        .padding(32)
        .frame(width: 360, height: 640, alignment: .leading)
        .background(HoloBackground(animated: false))
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) }
    }
}

// MARK: - Bandeau sur l'Accueil

struct JokerBanner: View {
    let draw: JokerDraw

    var body: some View {
        let c = draw.challenge
        HStack(spacing: 12) {
            JokerBadge()
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text("Carte Joker ·")
                    JokerCountdown(until: draw.expiresAt)
                }
                .font(Typo.label)
                .opacity(0.9)
                Text("\(c?.title ?? "Joker") · +\(c?.bonus ?? 0) pts")
                    .font(.system(size: 16, weight: .semibold))
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .opacity(0.8)
        }
        .foregroundStyle(.white)
        .padding(14)
        .background(HoloBackground())
        .cardSurface(glow: Theme.lilac, radius: 24)
    }
}

// MARK: - Icône Joker

/// Bonnet de fou à trois pointes et grelots : l'icône des cartes Joker (absente des symboles d'Apple).
struct JesterHat: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
        var path = Path()
        // Le bonnet : trois pointes recourbées.
        path.move(to: p(0.22, 0.74))
        path.addQuadCurve(to: p(0.08, 0.30), control: p(0.10, 0.58))
        path.addQuadCurve(to: p(0.38, 0.56), control: p(0.27, 0.33))
        path.addQuadCurve(to: p(0.50, 0.14), control: p(0.41, 0.30))
        path.addQuadCurve(to: p(0.62, 0.56), control: p(0.59, 0.30))
        path.addQuadCurve(to: p(0.92, 0.30), control: p(0.73, 0.33))
        path.addQuadCurve(to: p(0.78, 0.74), control: p(0.90, 0.58))
        path.closeSubpath()
        // Le bandeau.
        path.addRoundedRect(in: CGRect(origin: p(0.18, 0.74), size: CGSize(width: r.width * 0.64, height: r.height * 0.14)),
                            cornerSize: CGSize(width: r.width * 0.05, height: r.width * 0.05))
        // Les grelots au bout des pointes.
        for (x, y) in [(0.07, 0.22), (0.50, 0.06), (0.93, 0.22)] {   // posés au bout des pointes, sans chevaucher
            let d = r.width * 0.14
            path.addEllipse(in: CGRect(x: r.minX + x * r.width - d / 2, y: r.minY + y * r.height - d / 2, width: d, height: d))
        }
        return path
    }
}

/// Compte à rebours jusqu'à minuit, « 05:42:17 », mis à jour chaque seconde.
struct JokerCountdown: View {
    let until: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let left = max(0, Int(until.timeIntervalSince(ctx.date)))
            Text(String(format: "%02d:%02d:%02d", left / 3600, (left % 3600) / 60, left % 60))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
        }
    }
}

/// Rond en verre avec le bonnet de bouffon et ses grelots, comme les icônes des autres cartes.
struct JokerBadge: View {
    var size: CGFloat = 40

    var body: some View {
        JesterHat()
            .fill(.white)
            .frame(width: size * 0.66, height: size * 0.66)
            .frame(width: size, height: size)
            .background(Circle().fill(.white.opacity(0.18)))
            .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 1))
            .accessibilityLabel("Joker")
    }
}
