import SwiftUI
import SwiftData

/// Repas libre : restaurant, snack, repas chez des amis… Une carte toujours présente dans le Food Deck,
/// sans rien à préparer : on choisit les calories et les protéines en faisant défiler deux roues.
enum FreeMeal {
    /// Préfixe des repas libres enregistrés (ils ne font pas partie de la file des plats).
    static let keyPrefix = "free-"
    /// Clé de la carte « Repas libre » dans la file du Food Deck.
    static let cardKey = "repas-libre"
    /// Vert acide → menthe : une couleur qu'aucun plat n'utilise, pour la repérer tout de suite.
    static let palette = CardPalette(a: "B8FF1F", b: "2BF5B0", c: "00C2A8")

    static let kcalValues = Array(stride(from: 0, through: 3_000, by: 10))
    static let proteinValues = Array(stride(from: 0, through: 250, by: 5))
}

// MARK: - Carte du deck

struct FreeMealCardFace: View {
    /// Repas libres notés aujourd'hui.
    let todayCount: Int
    let todayKcal: Int
    /// Couleur des textes et des détails de la carte.
    private let ink = Color.white

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text("REPAS LIBRE · HORS RECETTES")
                    .font(Typo.eyebrow)
                    .tracking(1.4)
                    .foregroundStyle(ink.opacity(0.9))
                Spacer()
            }
            Spacer(minLength: 24)
            Text("Repas\nlibre")
                .font(Typo.display(Typo.large))
                .tracking(Typo.displayTracking(Typo.large))
                // Un peu d'air entre le nom et la ligne de dessous (le bas des lettres ne la frôle plus).
                .padding(.bottom, -Typo.titleTrim(Typo.large))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Text("Restaurant, snack, repas chez des amis…")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(ink.opacity(0.9))
                .lineLimit(2)
                .padding(.top, 4)
            HStack(spacing: 8) {
                chip(todayCount == 0 ? "Calories au choix" : "\(todayCount) aujourd’hui")
                chip(todayCount == 0 ? "Protéines au choix" : "\(todayKcal) kcal")
            }
            .padding(.top, 18)
        }
        .foregroundStyle(ink)
        // Légère ombre : le blanc reste lisible sur le vert clair.
        .shadow(color: .black.opacity(0.25), radius: 6, y: 1)
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 400)
        .deckContentFade()
        .background { CardGradient(palette: FreeMeal.palette) }
        .cardSurface(glow: FreeMeal.palette.b)
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .monospacedDigit()
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Capsule().fill(.black.opacity(0.14)))
            .overlay(Capsule().strokeBorder(ink.opacity(0.5), lineWidth: 1))
    }
}

// MARK: - Page

struct FreeMealPage: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \MealLog.date, order: .reverse) private var mealLogs: [MealLog]

    @State private var name = ""
    @State private var kcal = 600
    @State private var protein = 30
    @State private var added = 0

    var body: some View {
        let todayFree = mealLogs.filter {
            Calendar.current.isDateInToday($0.date) && $0.mealKey.hasPrefix(FreeMeal.keyPrefix)
        }
        // La page occupe toute la hauteur : le titre en haut, les roues au centre, le bouton en bas.
        // Les repas libres du jour s'ajoutent dessous (on fait alors défiler).
        GeometryReader { geo in
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow("Hors recettes")
                        .foregroundStyle(.white.opacity(0.75))
                    Text("Repas libre")
                        .font(Typo.display(Typo.large))
                        .tracking(Typo.displayTracking(Typo.large))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .padding(.top, 16)
                .reveal(0)

                Spacer(minLength: 28)

                // Deux roues : on fait défiler jusqu'à la bonne valeur.
                HStack(spacing: 12) {
                    wheel("Calories", unit: "kcal", selection: $kcal, values: FreeMeal.kcalValues)
                    wheel("Protéines", unit: "g", selection: $protein, values: FreeMeal.proteinValues)
                }
                .reveal(1)

                // Le nom, facultatif : sous les roues, plus discret.
                HStack(spacing: 12) {
                    Image(systemName: "pencil")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                    TextField("Restaurant, snack… (facultatif)", text: $name)
                        .font(.system(size: 17))
                        .submitLabel(.done)
                }
                .padding(.horizontal, 18)
                .frame(height: 56)
                .glassPanel(radius: Theme.panelRadius)
                .padding(.top, 14)
                .reveal(2)

                Spacer(minLength: 28)

                if !todayFree.isEmpty {
                    SectionHeader("Repas libres d’aujourd’hui").padding(.bottom, 10).reveal(3)
                    VStack(spacing: 0) {
                        ForEach(todayFree) { log in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(log.name).font(.system(size: 16))
                                    Text("\(log.kcal) kcal · \(log.protein) g · " + log.date.formatted(.dateTime.hour().minute().locale(Theme.fr)))
                                        .font(.system(size: 13))
                                        .foregroundStyle(Theme.secondary)
                                }
                                Spacer()
                                Button {
                                    withAnimation(Motion.standard) {
                                        context.delete(log)
                                        try? context.save()
                                    }
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 14, weight: .semibold))
                                        .frame(width: 36, height: 36)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.white.opacity(0.7))
                                .accessibilityLabel("Supprimer")
                            }
                            .frame(height: 56)
                            if log.id != todayFree.last?.id { Divider().overlay(.white.opacity(0.08)) }
                        }
                    }
                    .padding(.horizontal, 16)
                    .glassPanel()
                    .padding(.bottom, 20)
                    .reveal(3)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, Theme.margin)
            .frame(minHeight: geo.size.height, alignment: .top)
        }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(AuroraBackground(colors: FreeMeal.palette.aurora))
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button(action: add) {
                Label("Ajouter · \(kcal) kcal · \(protein) g", systemImage: "fork.knife")
                    .font(.system(size: 17, weight: .semibold))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 8)
        }
        .sensoryFeedback(Haptic.action, trigger: added)
    }

    private func wheel(_ label: String, unit: String, selection: Binding<Int>, values: [Int]) -> some View {
        VStack(spacing: 0) {
            Text(label.uppercased(with: Theme.fr))
                .font(Typo.eyebrow)
                .tracking(1.4)
                .foregroundStyle(.white.opacity(0.7))
                .padding(.top, 16)
            Picker(label, selection: selection) {
                ForEach(values, id: \.self) { v in
                    Text("\(v)").font(Typo.metric(30)).monospacedDigit().tag(v)
                }
            }
            .pickerStyle(.wheel)
            .frame(height: 200)
            .clipped()
            Text(unit)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
                .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity)
        .glassPanel(radius: Theme.panelRadius)
    }

    private func add() {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        context.insert(MealLog(date: .now, mealKey: FreeMeal.keyPrefix + UUID().uuidString,
                               name: title.isEmpty ? "Repas libre" : title, kcal: kcal, protein: protein))
        try? context.save()
        added += 1
        dismiss()
    }
}
