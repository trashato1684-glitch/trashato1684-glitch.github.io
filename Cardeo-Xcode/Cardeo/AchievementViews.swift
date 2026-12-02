import SwiftUI
import SwiftData
import UIKit
import PhotosUI

// MARK: - Médaille

/// Médaille en forme de petite carte, comme celles des decks : coins continus, dégradé vivant
/// aux couleurs de l'univers du succès, reflet et liseré lumineux, ombre colorée.
/// Les paliers se lisent comme une pile : bronze = 1 carte derrière, argent = 2, or = 3.
/// Verrouillée : carte sombre et translucide, icône à peine visible.
struct MedalView: View {
    let achievement: Achievement
    var tier: Int = 0
    var unlocked: Bool = true
    var size: CGFloat = 64
    /// Couleurs qui bougent lentement (grandes médailles). Fixe dans les grilles et l'image de partage.
    var animated: Bool = false

    /// Place réservée au-dessus de la médaille pour la pile des paliers (même hauteur pour toutes).
    static func height(for size: CGFloat) -> CGFloat { size * 1.27 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
        let layers = achievement.kind == .tiered && unlocked ? min(max(0, tier), 2) + 1 : 0
        let p = achievement.family.palette
        ZStack(alignment: .bottom) {
            // Cartes de derrière, de la plus lointaine à la plus proche.
            ForEach(0..<layers, id: \.self) { i in
                let depth = CGFloat(layers - i)
                shape
                    .fill(LinearGradient(colors: [p.1, p.2], startPoint: .top, endPoint: .bottom))
                    .overlay(shape.strokeBorder(.white.opacity(0.4), lineWidth: max(0.8, size * 0.012)))
                    .frame(width: size, height: size)
                    .scaleEffect(1 - 0.09 * depth, anchor: .top)
                    .offset(y: -size * 0.085 * depth)
                    .brightness(-0.12 * Double(depth))
                    .opacity(1 - 0.18 * Double(depth))
            }
            face(shape: shape, palette: p)
        }
        .frame(width: size, height: Self.height(for: size), alignment: .bottom)
    }

    private func face(shape: RoundedRectangle, palette p: (Color, Color, Color)) -> some View {
        let mesh: [Color] = [p.1, p.0, p.2, p.0, p.2, p.0, p.2, p.0, p.1]
        return ZStack {
            if unlocked {
                if animated {
                    LivingGradient(colors: mesh, speed: 1.8, amplitude: 0.24)
                } else {
                    MeshGradient(width: 3, height: 3, points: LivingGradient.points(t: 3, a: 0.24), colors: mesh)
                }
            } else {
                Theme.ink.opacity(0.55)
                Color.white.opacity(0.06)
            }
            // Reflet en haut, comme sur les cartes.
            LinearGradient(colors: [.white.opacity(unlocked ? 0.3 : 0.08), .clear],
                           startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.5))
            Image(systemName: achievement.symbol)
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundStyle(.white.opacity(unlocked ? 1 : 0.28))
                .shadow(color: .black.opacity(unlocked ? 0.3 : 0), radius: size * 0.05, y: size * 0.02)
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(unlocked ? 0.8 : 0.3), .white.opacity(0.1)],
                                              startPoint: .top, endPoint: .bottom),
                               lineWidth: max(1, size * 0.016))
        )
        .shadow(color: .black.opacity(0.5), radius: size * 0.12, y: size * 0.07)
        .shadow(color: unlocked ? p.0.opacity(0.4) : .clear, radius: size * 0.22, y: size * 0.1)
    }
}

extension Unlock {
    /// « Flamme · Or », « Plus lourd ».
    var displayTitle: String {
        guard let a = achievement else { return "" }
        return a.kind == .tiered ? "\(a.title) · \(Achievement.tierNames[min(tier, 2)])" : a.title
    }
}

// MARK: - Partage

/// Image verticale (format story) d'un succès obtenu.
struct AchievementShareCard: View {
    let achievement: Achievement
    let unlock: Unlock

    var body: some View {
        let colors = achievement.family.colors
        VStack(spacing: 0) {
            Text("CARDEO")
                .font(Typo.display(18))
                .tracking(4)
                .foregroundStyle(.white.opacity(0.8))
                .padding(.top, 54)
            Spacer()
            MedalView(achievement: achievement, tier: unlock.tier, size: 190)
            Text("SUCCÈS DÉBLOQUÉ")
                .font(.system(size: 13, weight: .semibold))
                .tracking(2.4)
                .foregroundStyle(.white.opacity(0.75))
                .padding(.top, 34)
            Text(unlock.displayTitle)
                .font(Typo.display(40))
                .tracking(Typo.displayTracking(40))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .padding(.top, 8)
            Text(achievement.detail(tier: unlock.tier))
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
                .padding(.top, 10)
            Spacer()
            Text(unlock.date.formatted(.dateTime.day().month(.wide).year().locale(Theme.fr)))
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
                .padding(.bottom, 54)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 32)
        .frame(width: 360, height: 640)
        .background {
            ZStack {
                Theme.ink
                RadialGradient(colors: [colors.0.opacity(0.75), .clear], center: .top, startRadius: 0, endRadius: 420)
                RadialGradient(colors: [colors.1.opacity(0.8), .clear], center: .bottom, startRadius: 0, endRadius: 380)
            }
        }
    }
}

enum AchievementShare {
    @MainActor
    static func image(for unlock: Unlock) -> Image? {
        guard let a = unlock.achievement else { return nil }
        let renderer = ImageRenderer(content: AchievementShareCard(achievement: a, unlock: unlock))
        renderer.scale = 3
        guard let ui = renderer.uiImage else { return nil }
        return Image(uiImage: ui)
    }
}

/// Bouton « Partager » : l'image du succès vers Instagram, Messages, etc.
struct ShareAchievementButton: View {
    let unlock: Unlock
    @State private var image: Image?

    var body: some View {
        Group {
            if let image {
                ShareLink(item: image, preview: SharePreview("\(unlock.displayTitle) · Cardeo", image: image)) {
                    Label("Partager", systemImage: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
            } else {
                ProgressView().frame(maxWidth: .infinity).frame(height: 44)
            }
        }
        .task(id: unlock.id) { image = AchievementShare.image(for: unlock) }
    }
}

// MARK: - Célébration

/// Feuille qui s'ouvre quand un succès vient d'être obtenu.
struct AchievementCelebration: View {
    let unlock: Unlock
    @Environment(\.dismiss) private var dismiss
    @State private var shown = false

    var body: some View {
        if let a = unlock.achievement {
            VStack(spacing: 14) {
                Eyebrow("Succès débloqué")
                    .padding(.top, 48)
                MedalView(achievement: a, tier: unlock.tier, size: 140, animated: true)
                    .scaleEffect(shown ? 1 : 0.3)
                    .rotationEffect(.degrees(shown ? 0 : -30))
                    .opacity(shown ? 1 : 0)
                    .padding(.vertical, 6)
                Text(unlock.displayTitle)
                    .font(Typo.display(Typo.medium))
                    .tracking(Typo.displayTracking(Typo.medium))
                    .multilineTextAlignment(.center)
                Text(a.detail(tier: unlock.tier))
                    .font(.system(size: 16))
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                Label("+\(a.bonus(tier: unlock.tier)) pts au Dayscore", systemImage: "sparkles")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.sun)
                Spacer(minLength: 8)
                HStack(spacing: 10) {
                    ShareAchievementButton(unlock: unlock)
                    Button { dismiss() } label: {
                        Text("Super")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 12)
            .sensoryFeedback(Haptic.reward, trigger: shown)
            .onAppear {
                withAnimation(Motion.bouncy.delay(0.15)) { shown = true }
            }
        }
    }
}

// MARK: - Accueil : derniers succès

struct RecentAchievementsRow: View {
    private var center: AchievementCenter { .shared }

    var body: some View {
        let recent = Array(center.recent.prefix(3))
        HStack(spacing: 10) {
            if recent.isEmpty, let first = Achievements.find("firstSession") {
                MedalView(achievement: first, unlocked: false, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ton premier succès t’attend")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Fais une séance cette semaine pour obtenir « Premier pas ».")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            } else {
                ForEach(recent) { u in
                    if let a = u.achievement {
                        VStack(spacing: 8) {
                            MedalView(achievement: a, tier: u.tier, size: 54)
                            Text(u.displayTitle)
                                .font(.system(size: 13, weight: .semibold))
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.8)
                            Text(u.date.formatted(.dateTime.weekday(.abbreviated).day().locale(Theme.fr)))
                                .font(Typo.label)
                                .foregroundStyle(Theme.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.secondary)
        }
        .foregroundStyle(.white)
        .padding(14)
        .glassPanel()
    }
}

// MARK: - Mes succès

/// Tous les succès : ceux de la semaine, les exploits et les paliers.
struct AchievementsView: View {
    @Query(sort: \Card.position) private var cards: [Card]
    @Query(sort: \SessionLog.date, order: .reverse) private var logs: [SessionLog]
    @Query private var setLogs: [SetLog]
    @Query private var meals: [MealLog]
    @State private var selected: MedalSelection?
    private var center: AchievementCenter { .shared }

    struct MedalSelection: Identifiable {
        let achievement: Achievement
        let tier: Int
        let unlock: Unlock?
        var id: String { "\(achievement.id)-\(tier)" }
    }

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        let input = AchievementInput(cards: cards, logs: logs, setLogs: setLogs, meals: meals,
                                     latestWeight: nil, goalWeight: 0, goalProtein: 0, lastNightSleep: nil)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                LargeTitle(title: "Mes succès",
                           subtitle: center.unlocks.isEmpty ? "Aucun succès pour l’instant"
                                : "\(center.unlocks.count) succès obtenus")
                    .reveal(0)

                SectionHeader("Cette semaine").reveal(1)
                Text("Ils reviennent chaque lundi.")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.secondary)
                    .padding(.top, -10)
                    .reveal(1)
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(Achievements.all.filter { $0.kind == .weekly }) { a in
                        let done = center.unlockedThisWeek(a.id)
                        let weeks = center.weeksCount(a.id)
                        let unlock = center.unlocks.last { $0.achievementID == a.id && $0.week == Week.id() }
                        medalCell(a, tier: 0, unlocked: done, caption: weeks > 0 ? "×\(weeks)" : nil) {
                            selected = MedalSelection(achievement: a, tier: 0, unlock: unlock)
                        }
                    }
                }
                .padding(14)
                .glassPanel()
                .reveal(2)

                SectionHeader("Exploits").reveal(3)
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(Achievements.all.filter { $0.kind == .once }) { a in
                        let unlock = center.unlocks.first { $0.achievementID == a.id }
                        medalCell(a, tier: 0, unlocked: unlock != nil, caption: nil) {
                            selected = MedalSelection(achievement: a, tier: 0, unlock: unlock)
                        }
                    }
                }
                .padding(14)
                .glassPanel()
                .reveal(3)

                SectionHeader("Paliers").reveal(4)
                VStack(spacing: 0) {
                    let tiered = Achievements.all.filter { $0.kind == .tiered }
                    ForEach(Array(tiered.enumerated()), id: \.element.id) { i, a in
                        tierRow(a, value: AchievementCenter.progress(of: a.id, input))
                        if i < tiered.count - 1 { Divider().overlay(.white.opacity(0.08)) }
                    }
                }
                .padding(.horizontal, 14)
                .glassPanel()
                .reveal(5)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(AuroraBackground())
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selected) { s in
            AchievementDetail(achievement: s.achievement, tier: s.tier, unlock: s.unlock,
                              progress: AchievementCenter.progress(of: s.achievement.id, input))
                .presentationDetents([.medium, .large])
        }
    }

    private func medalCell(_ a: Achievement, tier: Int, unlocked: Bool, caption: String?,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                MedalView(achievement: a, tier: tier, unlocked: unlocked, size: 58)
                Text(a.title)
                    .font(.system(size: 12, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(.white.opacity(unlocked ? 1 : 0.6))
                if let caption {
                    Text(caption)
                        .font(Typo.label)
                        .foregroundStyle(Theme.secondary)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private func tierRow(_ a: Achievement, value: Double) -> some View {
        let best = center.bestTier(a.id)
        let next = min(best + 1, a.thresholds.count - 1)
        let target = a.thresholds[next]
        let done = best == a.thresholds.count - 1
        let ratio = done ? 1 : min(1, value / max(1, target))
        let unlock = center.unlocks.last { $0.achievementID == a.id && $0.tier == max(0, best) && $0.week == nil }
        return Button {
            selected = MedalSelection(achievement: a, tier: max(0, best), unlock: best >= 0 ? unlock : nil)
        } label: {
            HStack(spacing: 12) {
                MedalView(achievement: a, tier: max(0, best), unlocked: best >= 0, size: 46)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(a.title)
                            .font(.system(size: 15, weight: .semibold))
                        if best >= 0 {
                            Text(Achievement.tierNames[best])
                                .font(Typo.label)
                                .foregroundStyle(Achievement.tierColors[best])
                        }
                        Spacer()
                        Text(done ? "Terminé" : "\(ProfileView.format(value)) / \(ProfileView.format(target)) \(a.unit)")
                            .font(Typo.label)
                            .monospacedDigit()
                            .foregroundStyle(Theme.secondary)
                    }
                    Capsule()
                        .fill(.white.opacity(0.12))
                        .frame(height: 5)
                        .overlay(alignment: .leading) {
                            GeometryReader { g in
                                Capsule()
                                    .fill(LinearGradient(colors: [a.family.colors.0, a.family.colors.1],
                                                         startPoint: .leading, endPoint: .trailing))
                                    .frame(width: g.size.width * ratio)
                            }
                        }
                }
            }
            .foregroundStyle(.white)
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Profil

/// Profil : la semaine dernière, le cumul depuis le début, les records, le poids et la régularité.
struct ProfileView: View {
    @Query(sort: \Card.position) private var cards: [Card]
    @Query(sort: \SessionLog.date, order: .reverse) private var logs: [SessionLog]
    @Query private var setLogs: [SetLog]
    @Query private var meals: [MealLog]
    @Query(sort: \WeightLog.date, order: .reverse) private var weightLogs: [WeightLog]
    @AppStorage("userName") private var userName = "Yann"
    @AppStorage("goalWeight") private var goalWeight: Double = 0
    @State private var recap: WeekRecap?
    @State private var showSettings = false
    @State private var avatarItem: PhotosPickerItem?
    @AppStorage("profilePhoto") private var profilePhoto = Data()

    /// Meilleure série d'un exercice (1RM estimé le plus haut).
    struct Record: Identifiable {
        let name: String
        let kg: Double
        let reps: Int
        let date: Date
        var id: String { name }
    }

    var body: some View {
        let last = WeekRecap.lastWeek(cards: cards, logs: logs, setLogs: setLogs, meals: meals, weightLogs: weightLogs)
        let records = Self.records(setLogs)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header.reveal(0)

                // La semaine dernière : l'essentiel, et les stories en un geste.
                SectionHeader("Ta semaine dernière").reveal(1)
                lastWeek(last).reveal(1)

                SectionHeader("Depuis le début").reveal(2)
                totals.reveal(2)

                if !records.isEmpty {
                    SectionHeader("Records").reveal(3)
                    recordsPanel(records).reveal(3)
                }

                if let weight = weightSummary {
                    SectionHeader("Poids").reveal(4)
                    weightPanel(weight).reveal(4)
                }

                SectionHeader("Régularité").reveal(5)
                regularity.reveal(5)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(AuroraBackground())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Réglages")
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .fullScreenCover(item: $recap) { r in WeekRecapView(recap: r) }
        .onChange(of: avatarItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let photo = ProfileAvatar.prepare(data) {
                    withAnimation(Motion.standard) { profilePhoto = photo }
                }
                avatarItem = nil
            }
        }
    }

    // MARK: En-tête

    private var header: some View {
        HStack(spacing: 14) {
            // Toucher l'avatar : choisir une photo. Appui long : la retirer.
            PhotosPicker(selection: $avatarItem, matching: .images) {
                ProfileAvatar(name: userName, size: 64)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(.white))
                            .offset(x: 2, y: 2)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Changer la photo de profil")
            .contextMenu {
                if !profilePhoto.isEmpty {
                    Button("Retirer la photo", systemImage: "trash", role: .destructive) {
                        withAnimation(Motion.standard) { profilePhoto = Data() }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(userName)
                    .font(Typo.display(Typo.medium))
                    .tracking(Typo.displayTracking(Typo.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(sinceLine)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(.top, 8)
    }

    private var sinceLine: String {
        guard let first = logs.last?.date else { return "Première séance à venir" }
        return "Sur Cardeo depuis " + first.formatted(.dateTime.month(.wide).year().locale(Theme.fr))
    }

    // MARK: Semaine dernière

    private func lastWeek(_ r: WeekRecap) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(r.dateRange)
                .font(Typo.label)
                .foregroundStyle(Theme.secondary)
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(r.days) { d in
                    VStack(spacing: 5) {
                        Capsule()
                            .fill(d.value >= 100 ? Theme.sun : Color.white.opacity(d.value > 0 ? 0.9 : 0.2))
                            .frame(height: max(5, CGFloat(min(d.value, 120)) * 0.55))
                        Text(d.date.formatted(.dateTime.weekday(.narrow).locale(Theme.fr)).uppercased())
                            .font(.system(size: 11, weight: .semibold))
                            .opacity(0.7)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 84, alignment: .bottom)
            HStack(spacing: 0) {
                miniStat("Dayscore", "\(r.average)", "moy.")
                miniStat("Séances", "\(r.sessions)", "")
                miniStat("Soulevé", Fmt.kg(r.volume), "kg")
                miniStat("Pas", (r.steps / 1000).formatted(.number.locale(Theme.fr)), "k")
            }
            Button { recap = r } label: {
                Label("Revoir ma semaine", systemImage: "play.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
        }
        .foregroundStyle(.white)
        .padding(16)
        .glassPanel()
    }

    private func miniStat(_ label: String, _ value: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(Typo.label)
                .foregroundStyle(Theme.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(Typo.metric(24))
                    .tracking(Typo.displayTracking(24))
                    .monospacedDigit()
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 11, weight: .medium))
                        .opacity(0.7)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Depuis le début

    private var totals: some View {
        let workouts = logs.filter { $0.volume > 0 || $0.setsTotal > 0 }
        let minutes = logs.reduce(0) { $0 + $1.durationSeconds } / 60
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            StatTile(label: "Séances", value: "\(workouts.count)")
            StatTile(label: "Soulevé", value: Fmt.kg(logs.reduce(0) { $0 + $1.volume }), unit: "kg")
            StatTile(label: "Entraînement", value: minutes < 60 ? "\(minutes)" : "\(minutes / 60)",
                     unit: minutes < 60 ? "min" : "h \(String(format: "%02d", minutes % 60))")
            StatTile(label: "Défis Joker", value: "\(JokerCenter.shared.completed)")
        }
    }

    // MARK: Records

    static func records(_ setLogs: [SetLog]) -> [Record] {
        let groups = Dictionary(grouping: setLogs.filter { $0.kg > 0 }) { Progression.key($0.exercise) }
        return groups.values.compactMap { sets -> Record? in
            guard let top = sets.max(by: { Progression.e1RM($0) < Progression.e1RM($1) }) else { return nil }
            return Record(name: top.exercise, kg: top.kg, reps: top.reps, date: top.date)
        }
        .sorted { $0.kg > $1.kg }
        .prefix(4)
        .map { $0 }
    }

    private func recordsPanel(_ records: [Record]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(records.enumerated()), id: \.element.id) { i, r in
                HStack(spacing: 12) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.sun)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.name)
                            .font(.system(size: 16, weight: .medium))
                            .lineLimit(1)
                        Text(r.date.formatted(.dateTime.day().month(.abbreviated).year().locale(Theme.fr)))
                            .font(Typo.label)
                            .foregroundStyle(Theme.secondary)
                    }
                    Spacer(minLength: 8)
                    Text("\(Fmt.weight(r.kg)) kg × \(r.reps)")
                        .font(.system(size: 16, weight: .semibold))
                        .monospacedDigit()
                }
                .frame(height: 56)
                if i < records.count - 1 { Divider().overlay(.white.opacity(0.08)) }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .glassPanel()
    }

    // MARK: Poids

    /// Poids actuel et évolution sur 30 jours (pesées de l'appli et d'Apple Santé).
    private var weightSummary: (now: Double, change: Double?)? {
        let all = (weightLogs.map { (date: $0.date, kg: $0.kg) } + (Health.shared.snapshot?.weights ?? []))
            .sorted { $0.date < $1.date }
        guard let latest = all.last else { return nil }
        let monthAgo = Calendar.current.date(byAdding: .day, value: -30, to: .now) ?? .now
        let before = all.last { $0.date <= monthAgo } ?? all.first { $0.date >= monthAgo }
        let change = before.flatMap { b in b.date < latest.date ? latest.kg - b.kg : nil }
        return (latest.kg, change)
    }

    private func weightPanel(_ w: (now: Double, change: Double?)) -> some View {
        NavigationLink { NutritionTrendView(focus: .weight) } label: {
            HStack(spacing: 10) {
                StatTile(label: "Actuel", value: Fmt.weight(w.now), unit: "kg")
                StatTile(label: "Sur 30 jours",
                         value: w.change.map { ($0 >= 0 ? "+" : "−") + Fmt.weight(abs($0)) } ?? "—",
                         unit: w.change == nil ? "" : "kg")
                StatTile(label: "Objectif", value: goalWeight > 0 ? Fmt.weight(goalWeight) : "—",
                         unit: goalWeight > 0 ? "kg" : "")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.plain)
    }

    // MARK: Régularité

    private var regularity: some View {
        let cal = Calendar.current
        let fourWeeksAgo = cal.date(byAdding: .day, value: -28, to: .now) ?? .now
        let recent = logs.filter { $0.date >= fourWeeksAgo }
        let perWeek = Double(recent.count) / 4
        let favorite = Dictionary(grouping: logs, by: \.cardName).max { $0.value.count < $1.value.count }
        return HStack(spacing: 10) {
            StatTile(label: "Séances / semaine", value: String(format: "%.1f", perWeek).replacingOccurrences(of: ".", with: ","),
                     note: "sur 4 semaines")
            StatTile(label: "Carte préférée", value: favorite?.key ?? "—",
                     note: favorite.map { "\($0.value.count) séance\($0.value.count > 1 ? "s" : "")" })
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    static func format(_ value: Double) -> String {
        Int(value.rounded(.down)).formatted(.number.locale(Theme.fr))
    }
}

/// Pastille ronde : ta photo de profil si tu en as choisi une, sinon l'initiale du prénom.
struct ProfileAvatar: View {
    let name: String
    var size: CGFloat = 44
    @AppStorage("profilePhoto") private var photo = Data()

    var body: some View {
        Group {
            if let image = Self.decoded(photo) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(String(name.prefix(1)).uppercased())
                    .font(Typo.display(size * 0.44))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(LinearGradient(colors: [Theme.violet, Theme.magenta],
                                               startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 1))
    }

    /// La photo de profil n'est décodée qu'une fois (l'avatar apparaît sur plusieurs écrans).
    private static let cache = NSCache<NSString, UIImage>()
    private static func decoded(_ data: Data) -> UIImage? {
        guard !data.isEmpty else { return nil }
        let key = "\(data.count)-\(data.hashValue)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }

    /// Recadre la photo en carré (centré) et la réduit à 400 px : légère à garder, nette à l'écran.
    static func prepare(_ data: Data) -> Data? {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let target: CGFloat = 400
        let scale = target / min(image.size.width, image.size.height)
        let drawn = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let square = UIGraphicsImageRenderer(size: CGSize(width: target, height: target), format: format).image { _ in
            image.draw(in: CGRect(x: (target - drawn.width) / 2, y: (target - drawn.height) / 2,
                                  width: drawn.width, height: drawn.height))
        }
        return square.jpegData(compressionQuality: 0.85)
    }
}

/// Détail d'un succès : comment l'obtenir, quand il a été obtenu, et partage.
struct AchievementDetail: View {
    let achievement: Achievement
    let tier: Int
    let unlock: Unlock?
    var progress: Double = 0

    var body: some View {
        VStack(spacing: 12) {
            MedalView(achievement: achievement, tier: tier, unlocked: unlock != nil, size: 120, animated: true)
                .padding(.top, 30)
            Text(unlock?.displayTitle ?? achievement.title)
                .font(Typo.display(Typo.small))
                .tracking(Typo.displayTracking(Typo.small))
                .multilineTextAlignment(.center)
            Text(achievement.kind == .tiered
                 ? achievement.details.enumerated().map { "\(Achievement.tierNames[$0.offset]) : \($0.element)" }.joined(separator: "\n")
                 : achievement.detail(tier: 0))
                .font(.system(size: 15))
                .foregroundStyle(.white.opacity(0.8))
                .multilineTextAlignment(.center)
            Text(status)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(unlock != nil ? Theme.positive : Theme.secondary)
                .padding(.top, 4)
            Spacer(minLength: 8)
            if let unlock {
                ShareAchievementButton(unlock: unlock)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Theme.margin)
        .padding(.bottom, 12)
    }

    private var status: String {
        if let unlock {
            let when = unlock.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Theme.fr))
            return "Obtenu le \(when) · +\(achievement.bonus(tier: unlock.tier)) pts"
        }
        if achievement.kind == .tiered, let first = achievement.thresholds.first {
            return "\(ProfileView.format(progress)) / \(ProfileView.format(first)) \(achievement.unit)"
        }
        return achievement.kind == .weekly ? "Pas encore cette semaine" : "Pas encore obtenu"
    }
}
