import SwiftUI
import UIKit
import AppIntents

// MARK: - Routes

/// Raccourcis venus de l'extérieur de l'appli : appui long sur l'icône, bouton Action, Siri, Raccourcis.
/// Chacun pose une « route » ; l'appli la lit dès qu'elle est au premier plan (voir RootView).
enum QuickRoute: String {
    /// Ouvre la séance en cours, sinon la carte du jour du Fitness Deck.
    case today
    /// Ouvre la page Repas libre.
    case freeMeal
    /// Valide la série en cours (ou passe le repos), sans toucher l'écran.
    case validateSet

    static let storageKey = "pendingQuickRoute"
    /// Demande de validation en attente, lue par l'écran de séance (horodatée pour ne jamais servir en retard).
    static let validateKey = "pendingValidateAt"
    static let validateNotification = Notification.Name("cardeo.validateSet")

    static func post(_ route: QuickRoute) {
        UserDefaults.standard.set(route.rawValue, forKey: storageKey)
    }

    /// Une validation demandée il y a moins de 30 secondes, consommée une seule fois.
    static func consumeValidate() -> Bool {
        let at = UserDefaults.standard.double(forKey: validateKey)
        guard at > 0 else { return false }
        UserDefaults.standard.removeObject(forKey: validateKey)
        return Date.now.timeIntervalSince1970 - at < 30
    }
}

// MARK: - Appui long sur l'icône

enum QuickActions {
    /// « Carte du jour » (avec le nom de la carte) et « Repas libre ».
    static func refresh(cardOfTheDay: String?) {
        UIApplication.shared.shortcutItems = [
            UIApplicationShortcutItem(type: QuickRoute.today.rawValue, localizedTitle: "Carte du jour",
                                      localizedSubtitle: cardOfTheDay,
                                      icon: UIApplicationShortcutIcon(systemImageName: "rectangle.stack.fill")),
            UIApplicationShortcutItem(type: QuickRoute.freeMeal.rawValue, localizedTitle: "Repas libre",
                                      localizedSubtitle: nil,
                                      icon: UIApplicationShortcutIcon(systemImageName: "fork.knife"))
        ]
    }

    static func handle(_ item: UIApplicationShortcutItem) {
        if let route = QuickRoute(rawValue: item.type) { QuickRoute.post(route) }
    }
}

/// Reçoit les raccourcis de l'icône, au lancement comme quand l'appli tourne déjà.
final class CardeoAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem { QuickActions.handle(item) }
        let config = UISceneConfiguration(name: nil, sessionRole: session.role)
        config.delegateClass = CardeoSceneDelegate.self
        return config
    }
}

final class CardeoSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        QuickActions.handle(shortcutItem)
        completionHandler(true)
    }
}

// MARK: - Bouton Action, Siri, Raccourcis

struct OpenCardOfTheDayIntent: AppIntent {
    static let title: LocalizedStringResource = "Carte du jour"
    static let description: IntentDescription? = IntentDescription("Ouvre la séance en cours, sinon la carte du jour du Fitness Deck.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickRoute.post(.today)
        return .result()
    }
}

struct ValidateSetIntent: AppIntent {
    static let title: LocalizedStringResource = "Valider la série"
    static let description: IntentDescription? = IntentDescription("Valide la série en cours de ta séance ; pendant le repos, passe le repos.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: QuickRoute.validateKey)
        QuickRoute.post(.validateSet)
        return .result()
    }
}

struct FreeMealIntent: AppIntent {
    static let title: LocalizedStringResource = "Repas libre"
    static let description: IntentDescription? = IntentDescription("Ouvre la page Repas libre pour noter un repas en deux gestes.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickRoute.post(.freeMeal)
        return .result()
    }
}

/// Proposés au bouton Action (Réglages › Bouton Action › Raccourci › Cardeo), à Siri et dans Raccourcis.
struct CardeoShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenCardOfTheDayIntent(),
                    phrases: ["Carte du jour dans \(.applicationName)", "Lance ma séance \(.applicationName)"],
                    shortTitle: "Carte du jour", systemImageName: "rectangle.stack.fill")
        AppShortcut(intent: ValidateSetIntent(),
                    phrases: ["Valide ma série dans \(.applicationName)", "Série validée \(.applicationName)"],
                    shortTitle: "Valider la série", systemImageName: "checkmark.circle.fill")
        AppShortcut(intent: FreeMealIntent(),
                    phrases: ["Repas libre dans \(.applicationName)"],
                    shortTitle: "Repas libre", systemImageName: "fork.knife")
    }
}
