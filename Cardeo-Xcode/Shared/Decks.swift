import Foundation
import Observation

// MARK: - Decks
//
// La bibliothèque contient toutes les cartes (et tous les repas). Un deck en est une sélection nommée :
// « Fitness Deck », « Cardio », « Prise de masse »… Un seul deck est actif à la fois dans chaque onglet :
// c'est lui que montrent le deck, l'Accueil et les widgets.
// Les decks sont rangés dans les réglages partagés de l'appli (App Group), lus aussi par les widgets.
// Une carte qu'aucun deck n'a encore jamais vue (nouvelle carte, carte reçue) rejoint le deck actif.

enum DeckKind: String, CaseIterable {
    case fitness, food

    /// Nom du premier deck, créé avec toutes les cartes existantes.
    var defaultName: String { self == .fitness ? "Fitness Deck" : "Food Deck" }
}

struct DeckInfo: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    /// Clés des cartes (ou des repas) du deck. L'ordre affiché reste celui de la bibliothèque.
    var keys: [String]

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "Deck sans nom" : trimmed
    }
}

@Observable
final class DeckStore {
    static let shared = DeckStore()

    private var decks: [DeckKind: [DeckInfo]] = [:]
    private var activeIDs: [DeckKind: String] = [:]
    /// Toutes les clés déjà rangées au moins une fois (pour reconnaître les nouvelles cartes).
    private var known: [DeckKind: Set<String>] = [:]

    private init() { reload() }

    /// Relit les decks enregistrés (les widgets, qui tournent à part, s'en servent avant chaque calcul).
    func reload() {
        let d = UserDefaults.cardeo
        for kind in DeckKind.allCases {
            if let data = d.data(forKey: "decks.\(kind.rawValue)"),
               let list = try? JSONDecoder().decode([DeckInfo].self, from: data) {
                decks[kind] = list
            } else {
                decks[kind] = []
            }
            activeIDs[kind] = d.string(forKey: "decks.\(kind.rawValue).active")
            known[kind] = Set((d.string(forKey: "decks.\(kind.rawValue).known") ?? "")
                .split(separator: ",").map(String.init))
        }
    }

    private func save(_ kind: DeckKind) {
        let d = UserDefaults.cardeo
        if let data = try? JSONEncoder().encode(decks[kind] ?? []) { d.set(data, forKey: "decks.\(kind.rawValue)") }
        d.set(activeIDs[kind], forKey: "decks.\(kind.rawValue).active")
        d.set((known[kind] ?? []).sorted().joined(separator: ","), forKey: "decks.\(kind.rawValue).known")
    }

    // MARK: Lecture

    func all(_ kind: DeckKind) -> [DeckInfo] { decks[kind] ?? [] }

    func active(_ kind: DeckKind) -> DeckInfo? {
        let list = all(kind)
        return list.first { $0.id == activeIDs[kind] } ?? list.first
    }

    /// Nom à afficher en titre de l'onglet.
    func title(_ kind: DeckKind) -> String { active(kind)?.displayName ?? kind.defaultName }

    /// Les cartes du deck actif, dans l'ordre de la bibliothèque.
    /// Une carte jamais rangée (tout juste créée ou reçue) en fait partie d'office.
    func members<T>(_ kind: DeckKind, of items: [T], key: (T) -> String) -> [T] {
        guard let deck = active(kind) else { return items }
        let inDeck = Set(deck.keys)
        let seen = known[kind] ?? []
        return items.filter { inDeck.contains(key($0)) || !seen.contains(key($0)) }
    }

    func contains(_ kind: DeckKind, key: String) -> Bool {
        guard let deck = active(kind) else { return true }
        return deck.keys.contains(key) || !(known[kind] ?? []).contains(key)
    }

    // MARK: Mise à jour

    /// À l'ouverture et quand la bibliothèque change : crée le premier deck (avec toutes les cartes)
    /// et range les nouvelles cartes dans le deck actif.
    func sync(_ kind: DeckKind, keys: [String]) {
        var list = all(kind)
        let seen = known[kind] ?? []
        let fresh = keys.filter { !seen.contains($0) }
        if list.isEmpty {
            guard !keys.isEmpty else { return }
            list = [DeckInfo(id: "\(kind.rawValue)-main", name: kind.defaultName, keys: keys)]
            activeIDs[kind] = list[0].id
        } else if !fresh.isEmpty, let i = list.firstIndex(where: { $0.id == active(kind)?.id }) {
            list[i].keys += fresh.filter { !list[i].keys.contains($0) }
        } else if fresh.isEmpty {
            return
        }
        decks[kind] = list
        known[kind] = seen.union(keys)
        save(kind)
    }

    func setActive(_ kind: DeckKind, id: String) {
        guard activeIDs[kind] != id, all(kind).contains(where: { $0.id == id }) else { return }
        activeIDs[kind] = id
        save(kind)
    }

    func rename(_ kind: DeckKind, to name: String) {
        guard let id = active(kind)?.id, var list = decks[kind],
              let i = list.firstIndex(where: { $0.id == id }) else { return }
        list[i].name = name
        decks[kind] = list
        save(kind)
    }

    /// Ajoute (ou retire) une carte du deck actif. Elle reste dans la bibliothèque.
    func setMember(_ kind: DeckKind, key: String, _ member: Bool) {
        guard let id = active(kind)?.id, var list = decks[kind],
              let i = list.firstIndex(where: { $0.id == id }) else { return }
        list[i].keys.removeAll { $0 == key }
        if member { list[i].keys.append(key) }
        decks[kind] = list
        known[kind, default: []].insert(key)
        save(kind)
    }

    /// Nouveau deck, qui devient le deck actif.
    @discardableResult
    func create(_ kind: DeckKind, name: String, keys: [String] = []) -> DeckInfo {
        let deck = DeckInfo(id: "\(kind.rawValue)-" + UUID().uuidString.prefix(8).lowercased(), name: name, keys: keys)
        decks[kind, default: []].append(deck)
        activeIDs[kind] = deck.id
        known[kind, default: []].formUnion(keys)
        save(kind)
        return deck
    }

    /// Supprime le deck actif (jamais le dernier). Ses cartes restent dans la bibliothèque.
    func deleteActive(_ kind: DeckKind) {
        guard all(kind).count > 1, let id = active(kind)?.id else { return }
        decks[kind]?.removeAll { $0.id == id }
        activeIDs[kind] = decks[kind]?.first?.id
        save(kind)
    }
}
