import Foundation
import ActivityKit
import AppIntents

/// Séance en cours sur l'écran verrouillé et dans la Dynamic Island (Live Activity) :
/// le chrono de la séance tout du long, et le compte à rebours pendant les repos.
/// Partagé entre l'appli (qui la lance) et l'extension widget (qui la dessine).
struct RestActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var start: Date
        var end: Date
        /// Exercice (ou superset) qu'on vient de terminer.
        var exercise: String
        /// Ce qui vient ensuite (nil si on reprend le même exercice).
        var next: String?
        /// Début de la séance : son chrono tourne en permanence. Hors repos, `end == start`.
        var sessionStart: Date? = nil
        /// Série qui suit le repos : « 100 kg × 6–8 » (nil hors repos).
        var nextSet: String? = nil
    }

    var cardName: String
    var hexA: String
    var hexB: String
    var hexC: String
}


// MARK: - Bouton « ✓ Série » de l'écran verrouillé

/// Valide la série en cours (ou passe le repos) depuis l'écran verrouillé ou la Dynamic Island,
/// sans déverrouiller ni ouvrir l'appli. iOS l'exécute dans l'appli, en arrière-plan.
struct LiveValidateSetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Valider la série"
    static let description: IntentDescription? = IntentDescription("Valide la série en cours, ou passe le repos.")
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        await LiveSessionBridge.run()
        return .result()
    }
}

/// Lien entre le bouton de l'écran verrouillé et l'écran de séance de l'appli.
@MainActor
enum LiveSessionBridge {
    /// Posé par l'écran de séance tant qu'il est ouvert.
    static var validate: (() -> Void)?

    static func run() {
        if let validate {
            validate()
        } else {
            // Séance pas en mémoire (appli fermée par iOS) : la demande est lue à la réouverture de la séance.
            UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: "pendingValidateAt")
        }
    }
}
