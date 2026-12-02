import SwiftUI
import SwiftData
import UIKit

// MARK: - Food Deck

struct MealDeckView: View {
    @Query(sort: \Meal.position) private var meals: [Meal]
    @Query(sort: \MealLog.date, order: .reverse) private var mealLogs: [MealLog]
    @AppStorage("mealQueue") private var queueRaw = ""
    @AppStorage("mealSettled") private var settledRaw = ""
    @AppStorage("goalKcal") private var goalKcal = 2600
    @AppStorage("goalProtein") private var goalProtein = 160
    @State private var opened: Meal?
    @State private var openedFree = false
    /// Repas libre demandé par un raccourci (icône, bouton Action, Siri).
    @AppStorage("pendingFreeMeal") private var pendingFreeMeal = false
    @Environment(\.selectedTab) private var selectedTab
    @State private var drag = DeckDragState()
    @Namespace private var zoom

    /// Les repas du deck affiché (choisi dans « Modifier »), parmi toute la bibliothèque.
    private var deckMeals: [Meal] { DeckStore.shared.members(.food, of: meals, key: \.key) }

    var body: some View {
        let meals = deckMeals
        let today = mealLogs.filter { Calendar.current.isDateInToday($0.date) }
        // Nombre de fois où chaque plat a été mangé aujourd'hui (on peut manger plusieurs fois le même).
        let eatenCount = Dictionary(today.map { ($0.mealKey, 1) }, uniquingKeysWith: +)
        let todayFree = today.filter { $0.mealKey.hasPrefix(FreeMeal.keyPrefix) }
        let byKey = Dictionary(meals.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let queue = Self.queue(queueRaw, meals: meals)
        // L'ordre suit la file : glisser à gauche fait défiler tous les plats, mangés compris,
        // et la carte « Repas libre », toujours présente.
        let ordered: [FoodDeckEntry] = queue.compactMap { key in
            key == FreeMeal.cardKey ? .free : byKey[key].map { .meal($0) }
        }
        let kcal = today.reduce(0) { $0 + $1.kcal }
        let protein = today.reduce(0) { $0 + $1.protein }
        let backdropNow = ordered.first.map { $0.palette.aurora } ?? Theme.aurora
        let backdropNext = ordered.dropFirst().first.map { $0.palette.aurora } ?? Theme.aurora

        GeometryReader { geo in
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    LargeTitle(title: DeckStore.shared.title(.food),
                               subtitle: today.count == 0 ? "Aucun repas noté aujourd’hui"
                                    : "\(today.count) repas aujourd’hui")
                    NavigationLink { MealDeckEditorView() } label: { DeckGlyph() }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Decks")
                        .padding(.top, 6)
                }
                .reveal(0)
                SwipeDeck(items: ordered,
                          onOpen: { entry in
                              switch entry {
                              case .meal(let meal): opened = meal
                              case .free: openedFree = true
                              }
                          },
                          // File relue au moment du geste : plusieurs cartes peuvent être renvoyées d'affilée.
                          onSkip: { entry in queueRaw = Queue.sendToBack(entry.id, in: Self.queue(queueRaw, meals: meals)) },
                          onDrag: { drag.x = $0 },
                          cardHeight: 400,
                          isCovered: opened != nil || openedFree,
                          isActive: selectedTab == .food) { entry in
                    switch entry {
                    case .meal(let meal):
                        MealCardFace(meal: meal, eatenCount: eatenCount[meal.key] ?? 0)
                            .cardTransitionSource(id: meal.key, in: zoom)
                    case .free:
                        FreeMealCardFace(todayCount: todayFree.count, todayKcal: todayFree.reduce(0) { $0 + $1.kcal })
                            .cardTransitionSource(id: FreeMeal.cardKey, in: zoom)
                    }
                }
                // La pile se distribue à chaque arrivée sur l'écran (voir SwipeDeck).
                // Toucher les jauges ouvre la courbe de poids et la moyenne des calories.
                NavigationLink { NutritionTrendView() } label: {
                    NutritionBars(kcal: kcal, goalKcal: goalKcal, protein: protein, goalProtein: goalProtein)
                }
                .buttonStyle(.plain)
                .reveal(2)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 14)
            // La page remplit l'écran : la pile de cartes prend toute la place entre le titre et le bas.
            .frame(height: max(geo.size.height, 720), alignment: .top)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        }
        .background(DeckBackdrop(drag: drag, current: backdropNow, upcoming: backdropNext))
        .fullScreenCover(item: $opened) { meal in
            CoverPage { MealDetailView(meal: meal) }
                .navigationTransition(.zoom(sourceID: meal.key, in: zoom))
        }
        .fullScreenCover(isPresented: $openedFree) {
            CoverPage { FreeMealPage() }
                .navigationTransition(.zoom(sourceID: FreeMeal.cardKey, in: zoom))
        }
        .onAppear {
            DeckStore.shared.sync(.food, keys: self.meals.map(\.key))
            settleEatenMeals()
            openPendingFreeMeal()
        }
        .onChange(of: pendingFreeMeal) { _, _ in openPendingFreeMeal() }
        .onChange(of: mealLogs.count) { _, _ in settleEatenMeals() }
        .onChange(of: self.meals.count) { _, _ in DeckStore.shared.sync(.food, keys: self.meals.map(\.key)) }
    }

    private func openPendingFreeMeal() {
        guard pendingFreeMeal else { return }
        pendingFreeMeal = false
        opened = nil
        openedFree = true
    }

    /// Un plat mangé passe une fois au fond de la file ; ensuite il tourne avec les autres.
    private func settleEatenMeals() {
        var eatenAt: [String: Date] = [:]
        // Les repas libres ne font pas partie de la file du Food Deck.
        for log in mealLogs where Calendar.current.isDateInToday(log.date) && eatenAt[log.mealKey] == nil
            && !log.mealKey.hasPrefix(FreeMeal.keyPrefix) {
            eatenAt[log.mealKey] = log.date
        }
        let c = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        let day = "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
        guard let update = Queue.settle(queue: Self.queue(queueRaw, meals: deckMeals), done: eatenAt,
                                        settledRaw: settledRaw, period: day) else { return }
        queueRaw = update.queue
        settledRaw = update.settled
    }

    /// File du Food Deck : les plats + la carte « Repas libre ».
    /// La première fois, le Repas libre se glisse en 2e position pour être vite trouvé.
    static func queue(_ raw: String, meals: [Meal]) -> [String] {
        var q = Queue.load(raw, keys: meals.map(\.key) + [FreeMeal.cardKey])
        if !raw.split(separator: ",").contains(Substring(FreeMeal.cardKey)) {
            q.removeAll { $0 == FreeMeal.cardKey }
            q.insert(FreeMeal.cardKey, at: min(1, q.count))
        }
        return q
    }
}

/// Élément de la pile du Food Deck : un plat, ou la carte « Repas libre ».
enum FoodDeckEntry: Identifiable {
    case meal(Meal)
    case free

    var id: String {
        switch self {
        case .meal(let meal): return meal.key
        case .free: return FreeMeal.cardKey
        }
    }

    var palette: CardPalette {
        switch self {
        case .meal(let meal): return meal.palette
        case .free: return FreeMeal.palette
        }
    }
}

struct MealCardFace: View {
    let meal: Meal
    /// Nombre de fois où le plat a été mangé aujourd'hui.
    let eatenCount: Int
    private var eatenToday: Bool { eatenCount > 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Eyebrow("Repas · \(meal.minutes) min")
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                if eatenToday {
                    Label(eatenCount > 1 ? "Mangé \(eatenCount)× aujourd’hui" : "Mangé aujourd’hui", systemImage: "checkmark")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .staticPill()
                } else {
                    CardBadge(kind: .grain)
                }
            }
            Spacer(minLength: 24)
            Text(meal.name)
                .font(Typo.display(Typo.large))
                .tracking(Typo.displayTracking(Typo.large))
                // Un peu d'air entre le nom et la ligne de dessous (le bas des lettres ne la frôle plus).
                .padding(.bottom, -Typo.titleTrim(Typo.large))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Text(meal.detail)
                .font(.system(size: 15, weight: .regular))
                .opacity(0.9)
                .lineLimit(2)
            // Les deux chiffres qui comptent ; le détail des macros est sur la page du plat.
            HStack(spacing: 22) {
                macro("\(meal.kcal)", "kcal")
                macro("\(meal.protein) g", "protéines")
            }
            .padding(.top, 18)
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 400)
        // Texte masqué pendant la distribution de la pile (voir SwipeDeck).
        .deckContentFade()
        .background {
            if eatenToday {
                PlayedGradient()
            } else {
                CardGradient(palette: meal.palette)
            }
        }
        .cardSurface(glow: eatenToday ? .black : meal.palette.a)
    }

    private func macro(_ value: String, _ label: String) -> some View {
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

struct NutritionBars: View {
    let kcal: Int
    let goalKcal: Int
    let protein: Int
    let goalProtein: Int
    /// Version tuile (Accueil) : remplit tout l'espace disponible, chiffres plus grands.
    var tile: Bool = false

    var body: some View {
        if tile {
            VStack(alignment: .leading, spacing: 0) {
                tileBar("Calories", value: kcal, goal: goalKcal, unit: "kcal", colors: [Color(hex: "FF7A00"), Theme.ember])
                Spacer(minLength: 10)
                tileBar("Protéines", value: protein, goal: goalProtein, unit: "g", colors: [Theme.cyan, Theme.violet])
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .glassPanel(radius: Theme.panelRadius)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                bar("Calories", value: kcal, goal: goalKcal, unit: "", colors: [Color(hex: "FF7A00"), Theme.ember])
                bar("Protéines", value: protein, goal: goalProtein, unit: " g", colors: [Theme.cyan, Theme.violet])
            }
            .padding(16)
            .glassPanel()
        }
    }

    private func tileBar(_ label: String, value: Int, goal: Int, unit: String, colors: [Color]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(Typo.label)
                .foregroundStyle(Theme.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(value)")
                    .font(Typo.metric(26))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(value)))
                Text("/ \(goal) \(unit)")
                    .font(Typo.label)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            progress(value: value, goal: goal, colors: colors)
        }
    }

    private func progress(value: Int, goal: Int, colors: [Color]) -> some View {
        Capsule()
            .fill(.white.opacity(0.12))
            .frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { g in
                    Capsule()
                        .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .frame(width: g.size.width * min(1, Double(value) / Double(max(1, goal))))
                        .shadow(color: colors.last?.opacity(0.6) ?? .clear, radius: 4)
                        .animation(Motion.hero, value: value)
                }
            }
    }

    private func bar(_ label: String, value: Int, goal: Int, unit: String, colors: [Color]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).font(.system(size: 14, weight: .medium))
                Spacer()
                Text("\(value)").font(Typo.metric(17)).monospacedDigit()
                    .contentTransition(.numericText(value: Double(value)))
                Text("/ \(goal)\(unit)").font(Typo.label).foregroundStyle(Theme.secondary)
            }
            Capsule()
                .fill(.white.opacity(0.12))
                .frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { g in
                        Capsule()
                            .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                            .frame(width: g.size.width * min(1, Double(value) / Double(max(1, goal))))
                            .shadow(color: colors.last?.opacity(0.6) ?? .clear, radius: 4)
                            .animation(Motion.hero, value: value)
                    }
                }
        }
    }
}

// MARK: - Recette

struct MealDetailView: View {
    let meal: Meal
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \MealLog.date, order: .reverse) private var mealLogs: [MealLog]
    @State private var editing = false

    var body: some View {
        let todayLogs = mealLogs.filter { $0.mealKey == meal.key && Calendar.current.isDateInToday($0.date) }
        let eatenLog = todayLogs.first
        let eatenCount = todayLogs.count
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Eyebrow("Repas · \(meal.minutes) min" + (meal.portions.map { " · \($0)" } ?? ""))
                    Spacer()
                    if eatenCount > 0 {
                        Label(eatenCount > 1 ? "Mangé \(eatenCount)× aujourd’hui" : "Mangé aujourd’hui", systemImage: "checkmark")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .glassEffect(.regular, in: .capsule)
                    } else {
                        CardBadge(kind: .grain, size: 44)
                    }
                }
                .padding(.top, 20)
                .reveal(0)
                if let data = meal.photo, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 220)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous)
                            .strokeBorder(.white.opacity(0.25), lineWidth: 1))
                        .padding(.top, 6)
                        .reveal(1)
                }
                Text(meal.name)
                    .font(Typo.display(Typo.large))
                    .tracking(Typo.displayTracking(Typo.large))
                    // Un peu d'air entre le nom et la ligne de dessous (le bas des lettres ne la frôle plus).
                    .padding(.bottom, -Typo.titleTrim(Typo.large))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .reveal(1)
                Text(meal.detail)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(.white.opacity(0.8))
                    .reveal(2)
                if let tagline = meal.tagline {
                    Text(tagline)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(meal.palette.b)
                        .reveal(2)
                }

                SectionHeader("Macros").padding(.top, 16).reveal(3)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    StatTile(label: "Calories", value: "\(meal.kcal)", unit: "kcal", tint: meal.palette.a)
                    StatTile(label: "Protéines", value: "\(meal.protein)", unit: "g", tint: meal.palette.a)
                    StatTile(label: "Glucides", value: "\(meal.carbs)", unit: "g", tint: meal.palette.a)
                    StatTile(label: "Lipides", value: "\(meal.fat)", unit: "g", tint: meal.palette.a)
                }
                .reveal(4)

                SectionHeader("Ingrédients").padding(.top, 16).reveal(5)
                VStack(spacing: 0) {
                    let items = meal.ingredientList
                    ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                        HStack {
                            Text(item.name).font(.system(size: 16))
                            Spacer()
                            Text(item.qty).font(.system(size: 15, weight: .regular)).foregroundStyle(Theme.secondary)
                        }
                        .frame(height: 48)
                        if i < items.count - 1 { Divider().overlay(.white.opacity(0.08)) }
                    }
                }
                .padding(.horizontal, 16)
                .glassPanel()
                .reveal(6)

                SectionHeader("Recette").padding(.top, 16).reveal(7)
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(Array(meal.stepList.enumerated()), id: \.offset) { i, step in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(i + 1)")
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 28, height: 28)
                                .glassEffect(.regular, in: .circle)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(step.title).font(.system(size: 16, weight: .semibold))
                                Text(step.text)
                                    .font(.system(size: 15, weight: .regular))
                                    .foregroundStyle(.white.opacity(0.8))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(16)
                .glassPanel()
                .reveal(8)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .background(AuroraBackground(colors: meal.palette.aurora))
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareCardButton(payload: SharedPayload(meal: meal))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { editing = true } label: { Image(systemName: "pencil") }
                    .accessibilityLabel("Modifier la recette")
            }
        }
        .sheet(isPresented: $editing) { MealEditor(meal: meal) }
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Group {
                if let eatenLog {
                    // Plat mangé : on reste sur la page pour pouvoir partager, puis « Terminé » ramène au deck.
                    VStack(spacing: 10) {
                        ShareActionsPanel(meal: meal, date: eatenLog.date)
                        HStack(spacing: 10) {
                            // On peut remanger le même plat dans la journée : chaque fois compte.
                            Button(action: eat) {
                                Label("Encore une fois", systemImage: "plus")
                                    .font(.system(size: 17, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                            }
                            .buttonStyle(.glass)
                            .controlSize(.large)
                            Button { dismiss() } label: {
                                Text("Terminé")
                                    .font(.system(size: 17, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                            }
                            .buttonStyle(.glass)
                            .controlSize(.large)
                        }
                    }
                    .transition(.blurReplace)
                } else {
                    Button(action: eat) {
                        Label("J’ai mangé ça", systemImage: "fork.knife")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 8)
            .sensoryFeedback(Haptic.action, trigger: eatenCount)
        }
    }

    private func eat() {
        withAnimation(Motion.standard) {
            context.insert(MealLog(date: .now, mealKey: meal.key, name: meal.name, kcal: meal.kcal, protein: meal.protein))
            try? context.save()
        }
    }
}
