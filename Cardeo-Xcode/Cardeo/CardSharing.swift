import SwiftUI
import SwiftData

// MARK: - Partage d'une carte (programme ou recette)
//
// Le lien partagé pointe vers une page web qui affiche la carte avec ses couleurs.
// Tout le contenu de la carte est dans le lien lui-même (après le #) : rien n'est envoyé
// sur un serveur. Depuis la page, « Ajouter à Cardeo » ouvre l'appli (cardeo://import?d=…),
// qui ajoute la carte à la bibliothèque.

enum ShareLinks {
    /// Adresse de la page de consultation (GitHub Pages).
    static let webBase = "https://trashato1684-glitch.github.io/"

    static func webURL(_ payload: SharedPayload) -> URL? {
        guard let code = payload.encoded() else { return nil }
        return URL(string: webBase + "#" + code)
    }

    static func importCode(from url: URL) -> String? {
        if let fragment = url.fragment(), !fragment.isEmpty { return fragment }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "d" })?.value
    }
}

/// Contenu d'une carte partagée. Noms de champs courts pour garder un lien compact.
struct SharedPayload: Codable {
    var v = 1
    var card: SharedCard?
    var meal: SharedMeal?
    /// Un deck entier : son nom et ses cartes (ou ses repas).
    var deck: SharedDeck?

    struct SharedDeck: Codable {
        var name: String
        var cards: [SharedCard]?
        var meals: [SharedMeal]?

        var count: Int { (cards?.count ?? 0) + (meals?.count ?? 0) }
        var isFood: Bool { meals != nil && cards == nil }
    }

    struct SharedCard: Codable {
        var name: String
        var sub: String
        var cat: String
        var motif: String?
        var a: String, b: String, c: String
        var min: Int
        var steps: String
        var ex: [SharedExercise]
    }

    struct SharedExercise: Codable {
        var n: String
        var r: Int
        var g: String?
        var s: [SharedSet]
    }

    struct SharedSet: Codable {
        var r: String
        var k: Double
    }

    struct SharedMeal: Codable {
        var name: String
        var detail: String
        var tag: String?
        var por: String?
        var kcal: Int, p: Int, c: Int, f: Int
        var a: String, b: String, c2: String
        var min: Int
        var ing: String
        var steps: String
    }

    var title: String { deck?.name ?? card?.name ?? meal?.name ?? "Carte" }

    // MARK: Encodage : JSON → compression → base64 (sûr dans une URL)

    func encoded() -> String? {
        guard let json = try? JSONEncoder().encode(self),
              let zipped = try? (json as NSData).compressed(using: .zlib) as Data else { return nil }
        return zipped.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func decode(_ code: String) -> SharedPayload? {
        var base64 = code
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64 += "=" }
        guard let zipped = Data(base64Encoded: base64),
              let json = try? (zipped as NSData).decompressed(using: .zlib) as Data else { return nil }
        return try? JSONDecoder().decode(SharedPayload.self, from: json)
    }
}

// MARK: - Carte ↔ contenu partagé

extension SharedPayload {
    init(card: Card) {
        self.card = Self.shared(card)
    }

    init(meal: Meal) {
        self.meal = Self.shared(meal)
    }

    /// Un deck entier, avec le programme de chaque carte.
    init(deck name: String, cards: [Card]) {
        self.deck = SharedDeck(name: name, cards: cards.map { Self.shared($0) }, meals: nil)
    }

    init(deck name: String, meals: [Meal]) {
        self.deck = SharedDeck(name: name, cards: nil, meals: meals.map { Self.shared($0) })
    }

    private static func shared(_ card: Card) -> SharedCard {
        SharedCard(
            name: card.name, sub: card.subtitle, cat: card.categoryKind.rawValue, motif: card.motif,
            a: card.hexA, b: card.hexB, c: card.hexC, min: card.targetMinutes, steps: card.restSteps,
            ex: card.sortedExercises.map { e in
                SharedExercise(n: e.name, r: e.restSeconds, g: e.group,
                               s: e.sortedSets.map { SharedSet(r: $0.reps, k: $0.kg) })
            })
    }

    private static func shared(_ meal: Meal) -> SharedMeal {
        SharedMeal(
            name: meal.name, detail: meal.detail, tag: meal.tagline, por: meal.portions,
            kcal: meal.kcal, p: meal.protein, c: meal.carbs, f: meal.fat,
            a: meal.hexA, b: meal.hexB, c2: meal.hexC, min: meal.minutes,
            ing: meal.ingredients, steps: meal.steps)
    }

    /// Ajoute le contenu à la bibliothèque. Renvoie l'onglet où il apparaît.
    /// Un deck reçu devient le deck actif de son onglet (l'ancien reste dans « Modifier »).
    @MainActor
    func insert(into context: ModelContext) -> AppTab? {
        if let deck {
            if let cards = deck.cards {
                let keys = cards.enumerated().map { i, c in Self.insert(c, offset: i, into: context) }
                DeckStore.shared.create(.fitness, name: deck.name, keys: keys)
                try? context.save()
                return .fitness
            }
            if let meals = deck.meals {
                let keys = meals.enumerated().map { i, m in Self.insert(m, offset: i, into: context) }
                DeckStore.shared.create(.food, name: deck.name, keys: keys)
                try? context.save()
                return .food
            }
            return nil
        }
        if let c = card {
            _ = Self.insert(c, offset: 0, into: context)
            try? context.save()
            return .fitness
        }
        if let m = meal {
            _ = Self.insert(m, offset: 0, into: context)
            try? context.save()
            return .food
        }
        return nil
    }

    /// Crée la carte dans la bibliothèque, à la fin. Renvoie sa clé.
    @MainActor
    private static func insert(_ c: SharedCard, offset: Int, into context: ModelContext) -> String {
        let key = "shared-" + UUID().uuidString.prefix(8).lowercased()
        do {
            let position = ((try? context.fetch(FetchDescriptor<Card>()))?.map(\.position).max() ?? 0) + 1 + offset
            let category = CardCategory(rawValue: c.cat) ?? .muscu
            let new = Card(key: key, name: c.name, subtitle: c.sub, isRest: category == .focus,
                           hexA: c.a, hexB: c.b, hexC: c.c, position: position,
                           targetMinutes: c.min, goal: "", restSteps: c.steps)
            new.motif = c.motif
            new.category = category.rawValue
            context.insert(new)
            for (i, e) in c.ex.enumerated() {
                let exercise = Exercise(name: e.n, position: i, restSeconds: e.r, group: e.g)
                exercise.card = new
                context.insert(exercise)
                for (j, s) in e.s.enumerated() {
                    let set = PlannedSet(position: j, reps: s.r, kg: s.k)
                    set.exercise = exercise
                    context.insert(set)
                }
            }
        }
        return key
    }

    /// Crée le repas dans la bibliothèque, à la fin. Renvoie sa clé.
    @MainActor
    private static func insert(_ m: SharedMeal, offset: Int, into context: ModelContext) -> String {
        let key = "shared-" + UUID().uuidString.prefix(8).lowercased()
        do {
            let position = ((try? context.fetch(FetchDescriptor<Meal>()))?.map(\.position).max() ?? 0) + 1 + offset
            let new = Meal(key: key, name: m.name, detail: m.detail, kcal: m.kcal, protein: m.p,
                           carbs: m.c, fat: m.f, hexA: m.a, hexB: m.b, hexC: m.c2, position: position,
                           minutes: m.min, ingredients: m.ing, steps: m.steps)
            new.tagline = m.tag
            new.portions = m.por
            context.insert(new)
        }
        return key
    }
}

// MARK: - Bouton de partage (barre du haut des pages de carte)

struct ShareCardButton: View {
    let payload: SharedPayload
    /// true = bouton rond en verre, posé à côté du bouton principal en bas de page.
    var inBottomBar = false

    var body: some View {
        if let url = ShareLinks.webURL(payload) {
            if inBottomBar {
                link(url) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 30, height: 44)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
            } else {
                link(url) { Image(systemName: "square.and.arrow.up") }
            }
        }
    }

    private func link<L: View>(_ url: URL, @ViewBuilder label: () -> L) -> some View {
        ShareLink(item: url,
                  subject: Text("\(payload.title) · Cardeo"),
                  message: Text(payload.deck != nil ? "Je te partage mon deck « \(payload.title) » sur Cardeo"
                                                    : "Je te partage ma carte « \(payload.title) » sur Cardeo"),
                  label: label)
            .accessibilityLabel("Partager la carte")
    }
}

// MARK: - Écran d'import (ouvert depuis le lien)

struct ImportRequest: Identifiable {
    let id = UUID()
    let payload: SharedPayload
}

struct ImportCardView: View {
    let payload: SharedPayload
    var onAdded: (AppTab) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    private var palette: CardPalette {
        if let c = payload.deck?.cards?.first { return CardPalette(a: c.a, b: c.b, c: c.c) }
        if let m = payload.deck?.meals?.first { return CardPalette(a: m.a, b: m.b, c: m.c2) }
        if let c = payload.card { return CardPalette(a: c.a, b: c.b, c: c.c) }
        if let m = payload.meal { return CardPalette(a: m.a, b: m.b, c: m.c2) }
        return CardPalette(a: "7B2CFF", b: "19C3FF", c: "E81E8C")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Eyebrow(payload.deck != nil ? "Deck partagé" : "Carte partagée")
                .padding(.top, 28)
            VStack(alignment: .leading, spacing: 6) {
                Text(categoryLabel)
                    .font(Typo.eyebrow)
                    .tracking(1.6)
                    .opacity(0.9)
                Spacer(minLength: 20)
                Text(payload.title)
                    .font(Typo.display(52))
                    .tracking(Typo.displayTracking(52))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                Text(summary)
                    .font(Typo.subtitle)
                    .opacity(0.9)
            }
            .foregroundStyle(.white)
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 260)
            .background(CardGradient(palette: palette))
            .cardSurface(glow: palette.a)

            Text(explanation)
                .font(.system(size: 15))
                .foregroundStyle(Theme.secondary)

            Spacer()

            Button {
                if let tab = payload.insert(into: context) {
                    dismiss()
                    onAdded(tab)
                }
            } label: {
                Label(payload.deck != nil ? "Ajouter ce deck" : "Ajouter à ma bibliothèque", systemImage: "plus")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
            }
            .buttonStyle(.glass)
            .controlSize(.large)

            Button("Plus tard") { dismiss() }
                .font(.system(size: 15, weight: .medium))
                .frame(maxWidth: .infinity)
                .foregroundStyle(Theme.secondary)
        }
        .padding(.horizontal, Theme.margin)
        .padding(.bottom, 12)
        .background(AuroraBackground(colors: palette.aurora))
        .presentationDragIndicator(.visible)
    }

    private var explanation: String {
        if let deck = payload.deck {
            return "Ses \(deck.count) cartes rejoindront ta bibliothèque et ce deck s'affichera dans l'onglet \(deck.isFood ? "Food" : "Fitness"). Ton deck actuel reste disponible depuis « Modifier »."
        }
        let tab = payload.card != nil ? "Fitness" : "Food"
        return "Elle rejoindra ta bibliothèque et ton deck \(tab) actuel. Tu pourras la modifier comme les autres."
    }

    private var categoryLabel: String {
        if let deck = payload.deck { return "DECK · \(deck.count) CARTES" }
        if let c = payload.card { return (CardCategory(rawValue: c.cat) ?? .muscu).label.uppercased() }
        return "REPAS"
    }

    private var summary: String {
        if let deck = payload.deck {
            let names = (deck.cards?.map(\.name) ?? []) + (deck.meals?.map(\.name) ?? [])
            return names.prefix(4).joined(separator: " · ") + (names.count > 4 ? "…" : "")
        }
        if let c = payload.card {
            return CardCategory(rawValue: c.cat) == .focus
                ? "\(c.min) min · méditation"
                : "\(c.ex.count) exercices · \(c.min) min"
        }
        if let m = payload.meal { return "\(m.kcal) kcal · \(m.p) g de protéines" }
        return ""
    }
}
