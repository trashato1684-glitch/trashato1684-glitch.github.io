import Foundation
import ActivityKit
import UserNotifications

/// Lance, met à jour et arrête la séance en cours (chrono de séance et repos) sur l'écran verrouillé,
/// et programme la notification « Repos terminé » (utile quand le téléphone est en poche).
enum RestLive {
    private static let notificationID = "cardeo.rest"

    /// Demande une seule fois l'autorisation d'envoyer des notifications.
    static func prepare() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func start(card: Card, exercise: String, next: String?, nextSet: String? = nil,
                      seconds: Int, sessionStart: Date? = nil) {
        let now = Date.now
        let end = now.addingTimeInterval(Double(seconds))
        scheduleNotification(after: seconds, next: [nextSet, next ?? exercise].compactMap { $0 }.joined(separator: " · "))

        let state = RestActivityAttributes.ContentState(start: now, end: end, exercise: exercise, next: next,
                                                        sessionStart: sessionStart, nextSet: nextSet)
        // Passé la fin du repos, l'activité devient « périmée » : retour au chrono de séance, « C'est reparti ».
        show(card: card, content: ActivityContent(state: state, staleDate: end))
    }

    /// Hors repos : le chrono de la séance et l'exercice en cours, sur l'écran verrouillé et dans la Dynamic Island.
    static func session(card: Card, startedAt: Date, exercise: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationID])
        let now = Date.now
        let state = RestActivityAttributes.ContentState(start: now, end: now, exercise: exercise, next: nil,
                                                        sessionStart: startedAt)
        show(card: card, content: ActivityContent(state: state, staleDate: nil))
    }

    private static func show(card: Card, content: ActivityContent<RestActivityAttributes.ContentState>) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = RestActivityAttributes(cardName: card.name, hexA: card.hexA, hexB: card.hexB, hexC: card.hexC)
        Task {
            let running = Activity<RestActivityAttributes>.activities.filter { $0.activityState == .active }
            if let current = running.first, current.attributes.cardName == attributes.cardName {
                await current.update(content)
            } else {
                for old in running { await old.end(nil, dismissalPolicy: .immediate) }
                _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
            }
        }
    }

    /// Repos passé ou séance terminée : on retire tout.
    static func end() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationID])
        Task {
            for activity in Activity<RestActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private static func scheduleNotification(after seconds: Int, next: String) {
        let content = UNMutableNotificationContent()
        content.title = "Repos terminé"
        content.body = "C’est reparti : \(next)"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(max(1, seconds)), repeats: false)
        // Même identifiant : un nouveau repos remplace le précédent.
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: notificationID, content: content, trigger: trigger))
    }
}
