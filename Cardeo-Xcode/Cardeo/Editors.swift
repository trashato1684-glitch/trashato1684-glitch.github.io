import SwiftUI
import SwiftData
import PhotosUI
import UIKit

// MARK: - Palettes et sélecteurs

struct PalettePreset: Identifiable {
    let id: String
    let a: String
    let b: String
    let c: String
}

/// Couleurs proposées pour les cartes et les plats, en deux étages.
enum Palettes {
    /// Étage 1 : couleurs simples, un dégradé dans une seule famille de couleur.
    static let simple: [PalettePreset] = [
        PalettePreset(id: "Braise", a: "E6162B", b: "FF7A45", c: "7A0A24"),
        PalettePreset(id: "Solaire", a: "FF7A00", b: "FFC21A", c: "B83A00"),
        PalettePreset(id: "Fuchsia", a: "E81E8C", b: "FF7AC6", c: "7A0A4F"),
        PalettePreset(id: "Améthyste", a: "7B2CFF", b: "C08CFF", c: "33107A"),
        PalettePreset(id: "Outremer", a: "2E14D9", b: "6A5CFF", c: "0E0750"),
        PalettePreset(id: "Électrique", a: "1E2BFF", b: "4FA8FF", c: "0B0F6B"),
        PalettePreset(id: "Lagon", a: "0FB5D6", b: "8DF0FF", c: "0B3E73"),
        PalettePreset(id: "Corail", a: "FF5A5F", b: "FFB199", c: "8A1C2B")
    ]

    /// Étage 2 : dégradés plus riches, qui marient plusieurs couleurs de la DA.
    /// Règle pour qu'ils restent harmonieux entre eux : des couleurs voisines sur le cercle chromatique
    /// (ou un accord chaud/froid adouci), et toujours une teinte profonde qui ancre la carte sur le noir.
    static let gradients: [PalettePreset] = [
        PalettePreset(id: "Nuit lavande", a: "6D5DFF", b: "E2D9FF", c: "1B1466"),
        PalettePreset(id: "Flamme", a: "FF3B1F", b: "FFD43B", c: "E8165A"),
        PalettePreset(id: "Aurore boréale", a: "1E2BFF", b: "19C3FF", c: "7B2CFF"),
        PalettePreset(id: "Incendie", a: "E6162B", b: "FF7A00", c: "E81E8C"),
        PalettePreset(id: "Nébuleuse", a: "2E14D9", b: "D9A6FF", c: "E81E8C"),
        PalettePreset(id: "Abysse", a: "0FB5D6", b: "8DF0FF", c: "2E14D9"),
        PalettePreset(id: "Lavande", a: "7B2CFF", b: "D9A6FF", c: "1E2BFF"),
        PalettePreset(id: "Crépuscule", a: "E81E8C", b: "FF7A00", c: "2E14D9"),
        PalettePreset(id: "Soleil", a: "FF7A00", b: "FFD43B", c: "FF3B1F"),
        PalettePreset(id: "Lagune", a: "19C3FF", b: "D9A6FF", c: "1E2BFF"),
        PalettePreset(id: "Néon", a: "7B2CFF", b: "E81E8C", c: "1E2BFF"),
        PalettePreset(id: "Glacier", a: "2E14D9", b: "19C3FF", c: "D9A6FF"),
        PalettePreset(id: "Rubis", a: "E6162B", b: "FF7AC6", c: "33107A")
    ]

    static var all: [PalettePreset] { simple + gradients }

    static func named(_ id: String) -> PalettePreset { all.first { $0.id == id } ?? simple[0] }
}

struct PalettePicker: View {
    @Binding var a: String
    @Binding var b: String
    @Binding var c: String
    /// Couleurs déjà prises par les autres cartes du deck (voir `PalettePicker.key`) → noms de ces cartes.
    var taken: [String: [String]] = [:]

    /// Clé d'une couleur, quelle que soit la casse des codes.
    static func key(_ a: String, _ b: String, _ c: String) -> String {
        [a, b, c].map { $0.uppercased() }.joined(separator: "|")
    }

    /// Le texte sous les couleurs, quand certaines sont déjà prises.
    static let takenNote = "Un point sous une couleur : elle est déjà prise par une autre carte du deck."

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            tier("Couleurs simples", Palettes.simple)
            tier("Dégradés", Palettes.gradients)
        }
        .padding(.vertical, 6)
    }

    private func tier(_ title: String, _ presets: [PalettePreset]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased(with: Theme.fr))
                .font(Typo.eyebrow)
                .tracking(1.2)
                .foregroundStyle(Theme.secondary)
            grid(presets)
        }
    }

    private func grid(_ presets: [PalettePreset]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 12) {
            ForEach(presets) { p in
                let on = p.a.caseInsensitiveCompare(a) == .orderedSame
                    && p.b.caseInsensitiveCompare(b) == .orderedSame
                    && p.c.caseInsensitiveCompare(c) == .orderedSame
                let usedBy = taken[Self.key(p.a, p.b, p.c)] ?? []
                Button {
                    withAnimation(Motion.snappy) { a = p.a; b = p.b; c = p.c }
                } label: {
                    CardGradient(palette: CardPalette(a: p.a, b: p.b, c: p.c), animated: false)
                        .frame(width: 40, height: 40)
                        .clipShape(Circle())
                        .padding(3)
                        .overlay(Circle().strokeBorder(.white, lineWidth: on ? 2 : 0))
                        .scaleEffect(on ? 1.06 : 1)
                        // Déjà prise : un petit point discret sous la pastille.
                        .overlay(alignment: .bottom) {
                            if !usedBy.isEmpty {
                                Circle()
                                    .fill(.white.opacity(0.7))
                                    .frame(width: 4, height: 4)
                                    .offset(y: 7)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(usedBy.isEmpty ? p.id : "\(p.id), déjà prise par \(usedBy.joined(separator: ", "))")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

struct MotifPicker: View {
    @Binding var selection: MotifKind

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
            ForEach(MotifKind.allCases) { kind in
                let on = kind == selection
                Button {
                    withAnimation(Motion.snappy) { selection = kind }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: kind.symbol)
                            .font(.system(size: 18, weight: .semibold))
                        Text(kind.label)
                            .font(Typo.label)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 60)
                    .background(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous)
                        .fill(Color.white.opacity(on ? 0.22 : 0.06)))
                    .overlay(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous)
                        .strokeBorder(Color.white.opacity(on ? 0.8 : 0.12), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.vertical, 6)
    }
}

/// Aperçu en direct d'une carte pendant qu'on la modifie.
struct CardPreview: View {
    let name: String
    let subtitle: String
    let palette: CardPalette
    let kind: MotifKind
    /// Carte Rest : aperçu avec la marée qui respire à ce rythme.
    var tide: BreathPattern? = nil
    /// Catégorie : une carte Cardio a son propre fond (le pouls lumineux).
    var category: CardCategory = .muscu

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Spacer()
                if tide != nil {
                    CardBadge(kind: .breath, size: 34)
                } else {
                    CardBadge(kind: kind, size: 34)
                }
            }
            Spacer(minLength: 8)
            Text(name.isEmpty ? "Sans nom" : name)
                .font(Typo.display(Typo.medium))
                .tracking(Typo.displayTracking(Typo.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(subtitle)
                .font(Typo.subtitle)
                .opacity(0.9)
                .lineLimit(1)
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 190)
        .background {
            if let tide {
                BreathingTide(palette: palette, pattern: tide, fixedLevel: 0.7) { _ in EmptyView() }
            } else {
                CardSkin(palette: palette, category: category)
            }
        }
        .cardSurface(glow: palette.a, radius: 28)
    }
}

/// Ligne de liste : petite carte + nom + détail.
struct DeckRow: View {
    let title: String
    let detail: String
    let palette: CardPalette
    let kind: MotifKind
    var chevron = true

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                CardGradient(palette: palette, animated: false)
                Image(systemName: kind.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 44, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous).strokeBorder(.white.opacity(0.5), lineWidth: 0.5))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.35))
            }
        }
        .padding(.vertical, 4)
    }
}

enum Clean {
    /// Enlève les caractères qui servent de séparateurs dans le stockage.
    static func field(_ s: String) -> String {
        s.replacingOccurrences(of: "|", with: "/")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    static func shortKey(_ prefix: String) -> String {
        prefix + "-" + String(UUID().uuidString.prefix(8)).lowercased()
    }

    /// Un superset doit compter au moins deux exercices qui se suivent.
    static func groups(of card: Card) {
        let list = card.sortedExercises
        var last: [String: Int] = [:]
        var broken: Set<String> = []
        var counts: [String: Int] = [:]
        for (i, e) in list.enumerated() {
            guard let g = e.group else { continue }
            if let prev = last[g], prev != i - 1 { broken.insert(g) }
            last[g] = i
            counts[g, default: 0] += 1
        }
        for e in list {
            if let g = e.group, broken.contains(g) || (counts[g] ?? 0) < 2 { e.group = nil }
        }
    }
}

// MARK: - Mon deck

/// Haut de l'écran « Modifier » : le deck affiché dans l'onglet (au choix parmi les siens) et son nom.
struct DeckChoiceSection: View {
    let kind: DeckKind
    private var store: DeckStore { .shared }

    var body: some View {
        Section {
            Picker("Deck affiché", selection: Binding(
                get: { store.active(kind)?.id ?? "" },
                set: { store.setActive(kind, id: $0) })) {
                ForEach(store.all(kind)) { deck in
                    Text(deck.displayName).tag(deck.id)
                }
            }
            .listRowBackground(Color.white.opacity(0.06))
            TextField("Nom du deck", text: Binding(
                get: { store.active(kind)?.name ?? "" },
                set: { store.rename(kind, to: $0) }))
                .listRowBackground(Color.white.opacity(0.06))
        } header: {
            Text("Deck")
        }
    }
}

/// Bas de l'écran « Modifier » : créer un autre deck, supprimer celui-ci.
struct DeckManageSection: View {
    let kind: DeckKind
    @State private var naming = false
    @State private var newName = ""
    @State private var confirmDelete = false
    private var store: DeckStore { .shared }

    var body: some View {
        Section {
            Button {
                newName = ""
                naming = true
            } label: {
                Label("Nouveau deck", systemImage: "rectangle.stack.badge.plus")
            }
            .listRowBackground(Color.white.opacity(0.06))
            if store.all(kind).count > 1 {
                Button(role: .destructive) { confirmDelete = true } label: {
                    Label("Supprimer ce deck", systemImage: "trash")
                }
                .listRowBackground(Color.white.opacity(0.06))
            }
        } footer: {
            Text("Un nouveau deck commence vide : ajoute-lui des cartes de ta bibliothèque. Supprimer un deck ne supprime pas ses cartes.")
        }
        .alert("Nouveau deck", isPresented: $naming) {
            TextField(kind == .fitness ? "Ex. Cardio, Prise de masse" : "Ex. Sèche, Batch cooking", text: $newName)
            Button("Annuler", role: .cancel) {}
            Button("Créer") {
                let name = newName.trimmingCharacters(in: .whitespaces)
                withAnimation(Motion.standard) {
                    _ = DeckStore.shared.create(kind, name: name.isEmpty ? "Nouveau deck" : name)
                }
            }
        }
        .confirmationDialog("Supprimer le deck « \(store.active(kind)?.displayName ?? "") » ? Ses cartes restent dans ta bibliothèque.",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Supprimer le deck", role: .destructive) {
                withAnimation(Motion.standard) { DeckStore.shared.deleteActive(kind) }
            }
        }
    }
}

/// Bouton « + » d'une carte de la bibliothèque : l'ajoute au deck affiché.
struct AddToDeckButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 24))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.white)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Ajouter au deck")
    }
}

struct DeckEditorView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Card.position) private var cards: [Card]
    @AppStorage("trainingQueue", store: .cardeo) private var queueRaw = ""
    @State private var editing: Card?
    @State private var creating = false
    @State private var pendingDelete: Card?
    private var store: DeckStore { .shared }

    var body: some View {
        let inDeck = store.members(.fitness, of: cards, key: \.key)
        let deckKeys = Set(inDeck.map(\.key))
        let library = cards.filter { !deckKeys.contains($0.key) }
        List {
            DeckChoiceSection(kind: .fitness)

            Section {
                ForEach(inDeck) { card in
                    Button { editing = card } label: { row(card) }
                        .listRowBackground(Color.white.opacity(0.06))
                        .swipeActions {
                            Button("Retirer") {
                                withAnimation(Motion.standard) { store.setMember(.fitness, key: card.key, false) }
                            }
                            .tint(.gray)
                        }
                }
                .onMove { move(inDeck, from: $0, to: $1) }
                Button { creating = true } label: {
                    Label("Créer une carte", systemImage: "plus")
                        .font(.system(size: 17, weight: .semibold))
                }
                .listRowBackground(Color.white.opacity(0.06))
            } header: {
                Text("Cartes du deck · \(inDeck.count)")
            } footer: {
                Text("Glisse une carte vers la gauche pour la retirer du deck : elle reste dans ta bibliothèque.")
            }

            if !library.isEmpty {
                Section {
                    ForEach(library) { card in
                        HStack(spacing: 10) {
                            Button { editing = card } label: { row(card, chevron: false) }
                                .buttonStyle(.borderless)
                            AddToDeckButton {
                                withAnimation(Motion.standard) { store.setMember(.fitness, key: card.key, true) }
                            }
                        }
                        .listRowBackground(Color.white.opacity(0.06))
                        .swipeActions {
                            Button("Supprimer", role: .destructive) { pendingDelete = card }
                        }
                    }
                } header: {
                    Text("Bibliothèque")
                }
            }

            DeckManageSection(kind: .fitness)
        }
        .scrollContentBackground(.hidden)
        .background(AuroraBackground())
        .navigationTitle("Decks")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // Le deck affiché, tel qu'il est : son nom et toutes ses cartes avec leur contenu.
                let title = store.title(.fitness)
                if let url = ShareLinks.webURL(SharedPayload(deck: title, cards: inDeck)) {
                    ShareLink(item: url,
                              subject: Text("\(title) · Cardeo"),
                              message: Text("Je te partage mon deck « \(title) » sur Cardeo : \(inDeck.map(\.name).joined(separator: ", ")).\n"),
                              preview: SharePreview("Deck « \(title) » · \(inDeck.count) cartes",
                                                    image: Image(systemName: "rectangle.stack.fill"))) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Partager le deck « \(title) »")
                    .disabled(inDeck.isEmpty)
                }
            }
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
        }
        // La barre d'onglets reste affichée : au retour vers le deck, elle est déjà là (pas de réapparition en retard).
        .sheet(item: $editing) { CardEditor(card: $0) }
        .sheet(isPresented: $creating) { CardEditor(card: nil) }
        .onAppear { store.sync(.fitness, keys: cards.map(\.key)) }
        .onChange(of: cards.count) { _, _ in store.sync(.fitness, keys: cards.map(\.key)) }
        .confirmationDialog("Supprimer la carte « \(pendingDelete?.name ?? "") » ? Son programme sera effacé, ton historique reste.",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                if let card = pendingDelete {
                    context.delete(card)
                    renumber(cards.filter { $0 !== card })
                    try? context.save()
                }
                pendingDelete = nil
            }
        }
    }

    private func row(_ card: Card, chevron: Bool = true) -> some View {
        DeckRow(title: card.name,
                detail: card.isRest
                    ? "\(card.subtitle) · \(card.steps.count) étapes"
                    : "\(card.subtitle) · \(card.exercises.count) exercices · \(card.targetMinutes) min",
                palette: card.palette, kind: MotifKind.of(card), chevron: chevron)
    }

    /// Réordonne les cartes du deck ; les autres cartes de la bibliothèque gardent leur place à la suite.
    private func move(_ inDeck: [Card], from source: IndexSet, to destination: Int) {
        var list = inDeck
        list.move(fromOffsets: source, toOffset: destination)
        let others = cards.filter { c in !list.contains { $0 === c } }
        renumber(list + others)
        queueRaw = ""
        try? context.save()
    }

    private func renumber(_ list: [Card]) {
        for (i, c) in list.enumerated() { c.position = i }
    }
}

// MARK: - Modifier / créer une carte

struct CardEditor: View {
    let card: Card?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Card.position) private var allCards: [Card]

    /// Couleurs des autres cartes du deck affiché.
    private var takenColors: [String: [String]] {
        let others = DeckStore.shared.members(.fitness, of: allCards, key: \.key)
            .filter { $0.key != card?.key && $0.key != draft?.key }
        return Dictionary(grouping: others) { PalettePicker.key($0.hexA, $0.hexB, $0.hexC) }
            .mapValues { $0.map(\.name) }
    }

    struct DraftStep: Identifiable {
        let id = UUID()
        var title: String
        var seconds: Int
    }

    @State private var name = ""
    @State private var subtitle = ""
    @State private var goal = ""
    @State private var minutes = 45
    @State private var category: CardCategory = .muscu
    private var isRest: Bool { category == .focus }
    @State private var a = Palettes.named("Braise").a
    @State private var b = Palettes.named("Braise").b
    @State private var c = Palettes.named("Braise").c
    @State private var motif: MotifKind = .push
    @State private var steps: [DraftStep] = []
    @State private var loaded = false
    /// Nouvelle carte : créée dès qu'on ajoute des exercices (supprimée si on annule).
    @State private var draft: Card?
    @State private var showProgram = false
    private var editedCard: Card? { card ?? draft }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CardPreview(name: name, subtitle: subtitle, palette: CardPalette(a: a, b: b, c: c), kind: motif,
                                tide: isRest ? BreathPattern.of(titles: steps.map(\.title)) : nil,
                                category: category)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section("Carte") {
                    TextField("Nom (ex. Push)", text: $name)
                    TextField("Sous-titre (ex. Pecs · Épaules)", text: $subtitle)
                    Stepper(value: $minutes, in: 5...180, step: 5) {
                        LabeledContent("Durée", value: "\(minutes) min")
                    }
                    Picker("Catégorie", selection: $category.animation()) {
                        ForEach(CardCategory.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                let taken = takenColors
                Section {
                    PalettePicker(a: $a, b: $b, c: $c, taken: taken)
                } header: {
                    Text("Couleurs")
                } footer: {
                    if !taken.isEmpty { Text(PalettePicker.takenNote) }
                }

                Section("Icône") {
                    MotifPicker(selection: $motif)
                }

                if isRest {
                    Section {
                        ForEach($steps) { $step in
                            VStack(alignment: .leading, spacing: 6) {
                                TextField("Étape", text: $step.title)
                                    .font(.system(size: 16, weight: .medium))
                                Stepper(value: $step.seconds, in: 30...1800, step: 30) {
                                    Text(Fmt.rest(step.seconds)).foregroundStyle(Theme.secondary)
                                }
                            }
                        }
                        .onDelete { steps.remove(atOffsets: $0) }
                        .onMove { steps.move(fromOffsets: $0, toOffset: $1) }
                        Button {
                            steps.append(DraftStep(title: "Nouvelle étape", seconds: 120))
                        } label: {
                            Label("Ajouter une étape", systemImage: "plus")
                        }
                    } header: {
                        Text("Étapes du focus")
                    } footer: {
                        Text("Total : \(Fmt.rest(steps.reduce(0) { $0 + $1.seconds })).")
                    }
                } else {
                    // Programme : exercices, séries et photos, aussi pendant la création de la carte.
                    Section("Programme") {
                        Button(action: openProgram) {
                            HStack {
                                LabeledContent("Exercices", value: "\(editedCard?.exercises.count ?? 0)")
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Theme.secondary)
                            }
                            .foregroundStyle(.white)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AuroraBackground(colors: CardPalette(a: a, b: b, c: c).aurora))
            .navigationTitle(card == nil ? "Nouvelle carte" : "Modifier la carte")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { cancel() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationDestination(isPresented: $showProgram) {
                if let edited = editedCard { ProgramEditorView(card: edited) }
            }
            // Carte en cours de création : on passe par « Annuler » ou « Enregistrer ».
            .interactiveDismissDisabled(draft != nil)
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let card else {
            steps = [DraftStep(title: "S’installer", seconds: 60), DraftStep(title: "Respiration", seconds: 240)]
            return
        }
        name = card.name
        subtitle = card.subtitle
        goal = card.goal
        minutes = card.targetMinutes
        category = card.categoryKind
        a = card.hexA
        b = card.hexB
        c = card.hexC
        motif = MotifKind.of(card)
        steps = card.steps.map { DraftStep(title: $0.title, seconds: $0.seconds) }
    }

    /// Ouvre le programme ; pour une nouvelle carte, la crée d'abord pour pouvoir y ajouter des exercices.
    private func openProgram() {
        if editedCard == nil {
            let next = ((try? context.fetch(FetchDescriptor<Card>()))?.map(\.position).max() ?? -1) + 1
            let d = Card(key: Clean.shortKey("c"), name: Clean.field(name).isEmpty ? "Nouvelle carte" : Clean.field(name),
                         subtitle: Clean.field(subtitle), isRest: false,
                         hexA: a, hexB: b, hexC: c, position: next, targetMinutes: minutes, goal: "")
            d.category = category.rawValue
            d.motif = motif.rawValue
            context.insert(d)
            draft = d
        }
        showProgram = true
    }

    private func cancel() {
        if card == nil, let draft {
            context.delete(draft)
            try? context.save()
        }
        dismiss()
    }

    private func save() {
        let stepsRaw = steps
            .filter { !Clean.field($0.title).isEmpty }
            .map { "\(Clean.field($0.title))|\($0.seconds)" }
            .joined(separator: "\n")
        let target: Card
        if let edited = editedCard {
            target = edited
        } else {
            let next = ((try? context.fetch(FetchDescriptor<Card>()))?.map(\.position).max() ?? -1) + 1
            target = Card(key: Clean.shortKey("c"), name: "", subtitle: "", isRest: isRest,
                          hexA: a, hexB: b, hexC: c, position: next, targetMinutes: minutes, goal: "")
            context.insert(target)
        }
        target.name = Clean.field(name)
        target.subtitle = Clean.field(subtitle)
        target.goal = Clean.field(goal)
        target.targetMinutes = isRest ? max(1, steps.reduce(0) { $0 + $1.seconds } / 60) : minutes
        target.isRest = isRest
        target.category = category.rawValue
        target.hexA = a
        target.hexB = b
        target.hexC = c
        target.motif = motif.rawValue
        target.restSteps = stepsRaw
        try? context.save()
        dismiss()
    }
}

// MARK: - Programme d'une carte

struct ProgramEditorView: View {
    let card: Card
    @Environment(\.modelContext) private var context
    @State private var editing: Exercise?
    @State private var adding = false

    var body: some View {
        List {
            Section {
                ForEach(card.sortedExercises) { e in
                    Button { editing = e } label: {
                        HStack(spacing: 12) {
                            // Vignette : la photo de l'exercice, ou son numéro s'il n'en a pas.
                            Group {
                                if let data = e.photo, let image = UIImage(data: data) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                } else {
                                    Text("\(e.position + 1)")
                                        .font(.system(size: 13, weight: .semibold))
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .background(Color.white.opacity(0.1))
                                }
                            }
                            .frame(width: 40, height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.name)
                                    .font(.system(size: 16, weight: .medium))
                                Text("\(e.sets.count) séries · repos \(Fmt.rest(e.restSeconds))")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.secondary)
                            }
                            Spacer()
                            if e.group != nil {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .foregroundStyle(Theme.secondary)
                                    .accessibilityLabel("Superset")
                            }
                        }
                        .foregroundStyle(.white)
                    }
                    .listRowBackground(Color.white.opacity(0.06))
                }
                .onMove(perform: move)
                .onDelete(perform: delete)
            } footer: {
                Text("Touche « Modifier » pour réordonner ou supprimer des exercices.")
            }
            Section {
                Button { adding = true } label: {
                    Label("Ajouter un exercice", systemImage: "plus")
                        .font(.system(size: 17, weight: .semibold))
                }
                .listRowBackground(Color.white.opacity(0.06))
            }
        }
        .scrollContentBackground(.hidden)
        .background(AuroraBackground(colors: card.palette.aurora))
        .navigationTitle("Programme \(card.name)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { EditButton() } }
        .sheet(item: $editing) { ExerciseEditor(card: card, exercise: $0) }
        .sheet(isPresented: $adding) { ExerciseEditor(card: card, exercise: nil) }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var list = card.sortedExercises
        list.move(fromOffsets: source, toOffset: destination)
        for (i, e) in list.enumerated() { e.position = i }
        Clean.groups(of: card)
        try? context.save()
    }

    private func delete(at offsets: IndexSet) {
        let list = card.sortedExercises
        let doomed = offsets.map { list[$0] }
        for e in doomed {
            card.exercises.removeAll { $0 === e }
            context.delete(e)
        }
        for (i, e) in card.sortedExercises.enumerated() { e.position = i }
        Clean.groups(of: card)
        try? context.save()
    }
}

// MARK: - Meal deck : liste des repas

struct MealDeckEditorView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Meal.position) private var meals: [Meal]
    @AppStorage("mealQueue") private var queueRaw = ""
    @State private var editing: Meal?
    @State private var creating = false
    @State private var pendingDelete: Meal?
    private var store: DeckStore { .shared }

    var body: some View {
        let inDeck = store.members(.food, of: meals, key: \.key)
        let deckKeys = Set(inDeck.map(\.key))
        let library = meals.filter { !deckKeys.contains($0.key) }
        List {
            DeckChoiceSection(kind: .food)

            Section {
                ForEach(inDeck) { meal in
                    Button { editing = meal } label: { row(meal) }
                        .listRowBackground(Color.white.opacity(0.06))
                        .swipeActions {
                            Button("Retirer") {
                                withAnimation(Motion.standard) { store.setMember(.food, key: meal.key, false) }
                            }
                            .tint(.gray)
                        }
                }
                .onMove { move(inDeck, from: $0, to: $1) }
                Button { creating = true } label: {
                    Label("Ajouter un repas", systemImage: "plus")
                        .font(.system(size: 17, weight: .semibold))
                }
                .listRowBackground(Color.white.opacity(0.06))
            } header: {
                Text("Repas du deck · \(inDeck.count)")
            } footer: {
                Text("Glisse un repas vers la gauche pour le retirer du deck : il reste dans ta bibliothèque.")
            }

            if !library.isEmpty {
                Section {
                    ForEach(library) { meal in
                        HStack(spacing: 10) {
                            Button { editing = meal } label: { row(meal, chevron: false) }
                                .buttonStyle(.borderless)
                            AddToDeckButton {
                                withAnimation(Motion.standard) { store.setMember(.food, key: meal.key, true) }
                            }
                        }
                        .listRowBackground(Color.white.opacity(0.06))
                        .swipeActions {
                            Button("Supprimer", role: .destructive) { pendingDelete = meal }
                        }
                    }
                } header: {
                    Text("Bibliothèque")
                }
            }

            DeckManageSection(kind: .food)
        }
        .scrollContentBackground(.hidden)
        .background(AuroraBackground())
        .navigationTitle("Decks")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // Le deck affiché, tel qu'il est : son nom et toutes ses cartes avec leur contenu.
                let title = store.title(.food)
                if let url = ShareLinks.webURL(SharedPayload(deck: title, meals: inDeck)) {
                    ShareLink(item: url,
                              subject: Text("\(title) · Cardeo"),
                              message: Text("Je te partage mon deck « \(title) » sur Cardeo : \(inDeck.map(\.name).joined(separator: ", ")).\n"),
                              preview: SharePreview("Deck « \(title) » · \(inDeck.count) cartes",
                                                    image: Image(systemName: "rectangle.stack.fill"))) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Partager le deck « \(title) »")
                    .disabled(inDeck.isEmpty)
                }
            }
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
        }
        // La barre d'onglets reste affichée : au retour vers le deck, elle est déjà là (pas de réapparition en retard).
        .sheet(item: $editing) { MealEditor(meal: $0) }
        .sheet(isPresented: $creating) { MealEditor(meal: nil) }
        .onAppear { store.sync(.food, keys: meals.map(\.key)) }
        .onChange(of: meals.count) { _, _ in store.sync(.food, keys: meals.map(\.key)) }
        .confirmationDialog("Supprimer « \(pendingDelete?.name ?? "") » ?",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                if let meal = pendingDelete {
                    context.delete(meal)
                    for (i, m) in meals.filter({ $0 !== meal }).enumerated() { m.position = i }
                    try? context.save()
                }
                pendingDelete = nil
            }
        }
    }

    private func row(_ meal: Meal, chevron: Bool = true) -> some View {
        DeckRow(title: meal.name,
                detail: "\(meal.kcal) kcal · \(meal.protein) g prot. · \(meal.minutes) min",
                palette: meal.palette, kind: .grain, chevron: chevron)
    }

    private func move(_ inDeck: [Meal], from source: IndexSet, to destination: Int) {
        var list = inDeck
        list.move(fromOffsets: source, toOffset: destination)
        let others = meals.filter { m in !list.contains { $0 === m } }
        for (i, m) in (list + others).enumerated() { m.position = i }
        queueRaw = ""
        try? context.save()
    }
}

// MARK: - Modifier / créer un repas (recette)

struct MealEditor: View {
    let meal: Meal?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Meal.position) private var allMeals: [Meal]

    /// Couleurs des autres repas du deck affiché.
    private var takenColors: [String: [String]] {
        let others = DeckStore.shared.members(.food, of: allMeals, key: \.key)
            .filter { $0.key != meal?.key }
        return Dictionary(grouping: others) { PalettePicker.key($0.hexA, $0.hexB, $0.hexC) }
            .mapValues { $0.map(\.name) }
    }

    struct DraftPair: Identifiable {
        let id = UUID()
        var first: String
        var second: String
    }

    @State private var name = ""
    @State private var detail = ""
    @State private var tagline = ""
    @State private var portions = "1 portion"
    @State private var minutes = 15
    @State private var kcal = 0
    @State private var protein = 0
    @State private var carbs = 0
    @State private var fat = 0
    @State private var a = Palettes.named("Soleil").a
    @State private var b = Palettes.named("Soleil").b
    @State private var c = Palettes.named("Soleil").c
    @State private var photo: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var ingredients: [DraftPair] = []
    @State private var steps: [DraftPair] = []
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CardPreview(name: name, subtitle: detail, palette: CardPalette(a: a, b: b, c: c), kind: .grain)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section("Recette") {
                    TextField("Nom du repas", text: $name)
                    TextField("Ingrédients principaux", text: $detail)
                    TextField("Accroche (ex. Riche en protéines…)", text: $tagline)
                    Stepper(value: $minutes, in: 1...240, step: 1) {
                        LabeledContent("Préparation", value: "\(minutes) min")
                    }
                    TextField("Portions", text: $portions)
                }

                Section("Photo") {
                    if let photo, let image = UIImage(data: photo) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 170)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
                            .listRowInsets(EdgeInsets())
                        Button("Retirer la photo", role: .destructive) { self.photo = nil }
                    }
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(photo == nil ? "Ajouter une photo" : "Changer la photo", systemImage: "camera")
                    }
                }

                Section("Macros") {
                    macroField("Calories", value: $kcal, unit: "kcal")
                    macroField("Protéines", value: $protein, unit: "g")
                    macroField("Glucides", value: $carbs, unit: "g")
                    macroField("Lipides", value: $fat, unit: "g")
                }

                let taken = takenColors
                Section {
                    PalettePicker(a: $a, b: $b, c: $c, taken: taken)
                } header: {
                    Text("Couleurs")
                } footer: {
                    if !taken.isEmpty { Text(PalettePicker.takenNote) }
                }

                Section("Ingrédients") {
                    ForEach($ingredients) { $item in
                        HStack {
                            TextField("Ingrédient", text: $item.first)
                            TextField("Quantité", text: $item.second)
                                .multilineTextAlignment(.trailing)
                                .foregroundStyle(Theme.secondary)
                                .frame(maxWidth: 110)
                        }
                    }
                    .onDelete { ingredients.remove(atOffsets: $0) }
                    Button {
                        ingredients.append(DraftPair(first: "", second: ""))
                    } label: {
                        Label("Ajouter un ingrédient", systemImage: "plus")
                    }
                }

                Section("Étapes") {
                    ForEach($steps) { $step in
                        VStack(alignment: .leading, spacing: 4) {
                            TextField("Titre de l’étape", text: $step.first)
                                .font(.system(size: 16, weight: .semibold))
                            TextField("Ce qu’il faut faire", text: $step.second, axis: .vertical)
                                .lineLimit(2...6)
                                .foregroundStyle(.white.opacity(0.8))
                        }
                    }
                    .onDelete { steps.remove(atOffsets: $0) }
                    Button {
                        steps.append(DraftPair(first: "Nouvelle étape", second: ""))
                    } label: {
                        Label("Ajouter une étape", systemImage: "plus")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AuroraBackground(colors: CardPalette(a: a, b: b, c: c).aurora))
            .navigationTitle(meal == nil ? "Nouveau repas" : "Modifier la recette")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        photo = ExerciseEditor.shrink(data)
                    }
                }
            }
            .onAppear(perform: load)
        }
    }

    private func macroField(_ label: String, value: Binding<Int>, unit: String) -> some View {
        LabeledContent(label) {
            HStack(spacing: 4) {
                TextField("0", value: value, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 80)
                Text(unit).foregroundStyle(Theme.secondary)
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let meal else {
            ingredients = [DraftPair(first: "", second: "")]
            steps = [DraftPair(first: "Préparer", second: "")]
            return
        }
        name = meal.name
        detail = meal.detail
        tagline = meal.tagline ?? ""
        portions = meal.portions ?? "1 portion"
        minutes = meal.minutes
        kcal = meal.kcal
        protein = meal.protein
        carbs = meal.carbs
        fat = meal.fat
        a = meal.hexA
        b = meal.hexB
        c = meal.hexC
        photo = meal.photo
        ingredients = meal.ingredientList.map { DraftPair(first: $0.name, second: $0.qty) }
        steps = meal.stepList.map { DraftPair(first: $0.title, second: $0.text) }
    }

    private func save() {
        let ing = ingredients
            .filter { !Clean.field($0.first).isEmpty }
            .map { "\(Clean.field($0.first))|\(Clean.field($0.second))" }
            .joined(separator: "\n")
        let stp = steps
            .filter { !Clean.field($0.first).isEmpty || !Clean.field($0.second).isEmpty }
            .map { "\(Clean.field($0.first))|\(Clean.field($0.second))" }
            .joined(separator: "\n")
        let target: Meal
        if let meal {
            target = meal
        } else {
            let next = ((try? context.fetch(FetchDescriptor<Meal>()))?.map(\.position).max() ?? -1) + 1
            target = Meal(key: Clean.shortKey("m"), name: "", detail: "", kcal: 0, protein: 0, carbs: 0, fat: 0,
                          hexA: a, hexB: b, hexC: c, position: next, minutes: minutes, ingredients: "", steps: "")
            context.insert(target)
        }
        target.name = Clean.field(name)
        target.detail = Clean.field(detail)
        target.tagline = Clean.field(tagline).isEmpty ? nil : Clean.field(tagline)
        target.portions = Clean.field(portions).isEmpty ? nil : Clean.field(portions)
        target.minutes = minutes
        target.kcal = kcal
        target.protein = protein
        target.carbs = carbs
        target.fat = fat
        target.hexA = a
        target.hexB = b
        target.hexC = c
        target.photo = photo
        target.ingredients = ing
        target.steps = stp
        try? context.save()
        dismiss()
    }
}
