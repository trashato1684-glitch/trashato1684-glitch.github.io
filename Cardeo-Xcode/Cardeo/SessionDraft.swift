import Foundation

/// Séance en cours, enregistrée au fil de l'eau : si iOS ferme l'appli pendant un repos,
/// ou si on quitte la page par erreur, la séance reprend là où elle s'était arrêtée.
/// Une seule séance en cours à la fois. Effacée quand la séance est terminée ou abandonnée.
struct SessionDraft: Codable {
    var cardKey: String
    var startedAt: Date?
    /// Séries validées, par exercice (clé = `SessionDraft.key(for:)`).
    var done: [String: [Int]]
    var rests: Int
    var shortRests: Int
    var restEnd: Date?
    var restTotal: Double
    var savedAt: Date

    private static let storageKey = "sessionDraft"
    /// Au-delà, une séance oubliée n'est plus reprise.
    private static let maxAge: TimeInterval = 6 * 3600

    /// Identifiant stable d'un exercice dans sa carte.
    static func key(position: Int, name: String) -> String { "\(position)|\(name)" }

    /// Séance en cours pour cette carte, si elle existe et n'est pas trop ancienne.
    static func load(for cardKey: String) -> SessionDraft? {
        guard let current else { return nil }
        return current.cardKey == cardKey ? current : nil
    }

    /// Séance en cours, quelle que soit la carte.
    static var current: SessionDraft? {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let draft = try? JSONDecoder().decode(SessionDraft.self, from: data) else { return nil }
        guard Date.now.timeIntervalSince(draft.savedAt) < maxAge else {
            clear()
            return nil
        }
        return draft
    }

    func save() {
        var copy = self
        copy.savedAt = .now
        if let data = try? JSONEncoder().encode(copy) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: storageKey)
    }
}
