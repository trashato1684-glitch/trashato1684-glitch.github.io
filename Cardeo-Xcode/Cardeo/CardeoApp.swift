import SwiftUI
import SwiftData
import WidgetKit
import UIKit
import UserNotifications

@main
struct CardeoApp: App {
    @Environment(\.scenePhase) private var scenePhase
    /// Raccourcis de l'icône (appui long).
    @UIApplicationDelegateAdaptor(CardeoAppDelegate.self) private var appDelegate

    init() {
        // Les notifications (Joker, fin de repos) s'affichent aussi quand l'appli est ouverte.
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
        // Titres de pages dans la barre de navigation : même police ronde et très grasse.
        func rounded(_ size: CGFloat) -> UIFont {
            Typo.displayUIFont(size)
        }
        let bar = UINavigationBar.appearance()
        bar.titleTextAttributes = [.font: rounded(17)]
        bar.largeTitleTextAttributes = [.font: rounded(34)]
    }

    let container: ModelContainer = {
        let container = SharedStore.makeContainer()
        Seed.run(ModelContext(container))
        return container
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
        .onChange(of: scenePhase) { _, phase in
            // Les widgets se mettent à jour dès qu'on quitte l'appli.
            if phase == .background { WidgetCenter.shared.reloadAllTimelines() }
            // Apple Santé relu à chaque retour dans l'appli.
            if phase == .active { Task { await Health.shared.refresh() } }
        }
    }
}

enum AppTab: Hashable {
    case home, fitness, food, dayscore
}

extension EnvironmentValues {
    /// Onglet affiché : les decks redistribuent leurs cartes quand on revient sur leur onglet.
    @Entry var selectedTab: AppTab = .home
}

struct RootView: View {
    @State private var tab: AppTab = .home
    /// Carte à ouvrir depuis un widget (lue par le Training deck).
    @AppStorage("pendingCardKey") private var pendingCardKey = ""
    /// Carte reçue par un lien de partage, en attente d'ajout.
    @State private var importing: ImportRequest?
    /// Séance en cours (voir SessionDraft) : son chrono reste visible sur tous les onglets.
    @AppStorage("sessionDraft") private var draftData: Data?

    // Données lues pour calculer les succès.
    @Query(sort: \Card.position) private var cards: [Card]
    @Query(sort: \SessionLog.date, order: .reverse) private var logs: [SessionLog]
    @Query private var setLogs: [SetLog]
    @Query private var meals: [MealLog]
    @Query(sort: \WeightLog.date, order: .reverse) private var weightLogs: [WeightLog]
    @AppStorage("goalWeight") private var goalWeight: Double = 0
    @AppStorage("goalProtein") private var goalProtein = 160
    /// Succès en cours de célébration.
    @State private var celebrating: Unlock?
    /// « Ta semaine » : le bilan de la semaine écoulée, montré une fois, au premier lancement de la semaine.
    @State private var recap: WeekRecap?
    @AppStorage("recapShownWeek", store: .cardeo) private var recapShownWeek = ""
    private var center: AchievementCenter { .shared }
    private var pulse: DayscorePulse { .shared }
    @State private var evaluationTask: Task<Void, Never>?
    @Environment(\.scenePhase) private var scenePhase
    /// Raccourci en attente (icône, bouton Action, Siri) : voir QuickRoute.
    @AppStorage(QuickRoute.storageKey) private var pendingRoute = ""
    /// Page Repas libre à ouvrir (lue par le Food Deck).
    @AppStorage("pendingFreeMeal") private var pendingFreeMeal = false

    var body: some View {
        TabView(selection: $tab) {
            Tab("Accueil", systemImage: "house.fill", value: AppTab.home) {
                NavigationStack { HomeView() }
            }
            Tab("Fitness", systemImage: "dumbbell.fill", value: AppTab.fitness) {
                NavigationStack { TrainingDeckView() }
            }
            Tab("Food", systemImage: "fork.knife", value: AppTab.food) {
                NavigationStack { MealDeckView() }
            }
            Tab("Dayscore", systemImage: "gauge.with.needle", value: AppTab.dayscore) {
                NavigationStack { DayscoreView() }
            }
        }
        .environment(\.selectedTab, tab)
        // Séance commencée puis quittée : une pastille au-dessus de la barre d'onglets
        // garde son chrono en vue ; la toucher ramène à la séance.
        .overlay(alignment: .bottom) {
            if draftData != nil, let draft = SessionDraft.current, let started = draft.startedAt,
               let card = cards.first(where: { $0.key == draft.cardKey }) {
                SessionPill(card: card, startedAt: started, restEnd: draft.restEnd) {
                    pendingCardKey = card.key
                    tab = .fitness
                }
                .padding(.bottom, 74)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.standard, value: draftData != nil)
        // Points gagnés : la jauge du Dayscore glisse en haut de l'écran, se remplit, puis s'efface.
        .overlay(alignment: .top) {
            if let event = pulse.current {
                DayscorePulseBanner(event: event) {
                    pulse.finish()
                    showNextCelebration()
                    flushPulse()
                }
                .id(event.id)
                .padding(.top, 4)
            }
        }
        // Petits messages d'information (ex. séance vide supprimée) : juste au-dessus de la barre d'onglets
        // (et au-dessus de la pastille de séance si elle est affichée).
        .overlay(alignment: .bottom) {
            if let message = AppToast.shared.current {
                AppToastView(message: message)
                    .padding(.bottom, draftData != nil ? 134 : 78)
            }
        }
        .tint(.white)
        .preferredColorScheme(.dark)
        // Petit cran sous le doigt à chaque changement d'onglet.
        .sensoryFeedback(Haptic.change, trigger: tab)
        .sheet(item: $importing) { request in
            ImportCardView(payload: request.payload) { tab = $0 }
        }
        // Succès : recalculés dès que les données bougent, célébrés un par un.
        .sheet(item: $celebrating, onDismiss: showNextCelebration) { unlock in
            AchievementCelebration(unlock: unlock)
                .presentationDetents([.medium])
        }
        .fullScreenCover(item: $recap, onDismiss: showNextCelebration) { r in
            WeekRecapView(recap: r)
        }
        .task {
            // Premier lancement avec les decks : « Fitness Deck » reprend toutes les cartes existantes.
            DeckStore.shared.sync(.fitness, keys: cards.map(\.key))
            // Carte du jour : la plus logique passe en tête du deck affiché (une fois par jour).
            DeckCoach.applyDaily(cards: DeckStore.shared.members(.fitness, of: cards, key: \.key), logs: logs)
            evaluateAchievements()
            // Laisse l'appli s'installer avant de montrer le bilan.
            try? await Task.sleep(for: .seconds(1.2))
            showWeekRecapIfNeeded()
        }
        // Fin de séance : séances et séries changent en même temps ; un seul calcul pour les deux.
        .onChange(of: logs.count) { _, _ in scheduleEvaluation() }
        .onChange(of: setLogs.count) { _, _ in scheduleEvaluation() }
        .onChange(of: meals.count) { _, _ in scheduleEvaluation() }
        .onChange(of: weightLogs.count) { _, _ in scheduleEvaluation() }
        .onChange(of: Health.shared.snapshot?.steps) { _, _ in scheduleEvaluation() }
        .onChange(of: center.pending.count) { _, _ in showNextCelebration() }
        // Cartes Joker : tirage de la semaine, et succès « Joker » quand un défi est relevé.
        .task { JokerCenter.shared.refresh() }
        .task { handleQuickRoute() }
        .onChange(of: pendingRoute) { _, _ in handleQuickRoute() }
        .onChange(of: scenePhase) { _, phase in
            // En quittant l'appli : le raccourci « Carte du jour » de l'icône affiche le nom de la carte.
            if phase == .background { QuickActions.refresh(cardOfTheDay: cardOfTheDay?.name) }
            guard phase == .active else { return }
            handleQuickRoute()
            DeckCoach.applyDaily(cards: DeckStore.shared.members(.fitness, of: cards, key: \.key), logs: logs)
            JokerCenter.shared.refresh()
            showWeekRecapIfNeeded()
        }
        .onChange(of: JokerCenter.shared.completed) { _, _ in scheduleEvaluation() }
        .onChange(of: center.coverDepth) { _, _ in
            // Page refermée : d'abord la jauge des points gagnés, puis les succès.
            flushPulse()
            showNextCelebration()
        }
        .onChange(of: celebrating == nil && recap == nil) { _, _ in flushPulse() }
        .onOpenURL { url in
            // cardeo://card/push, cardeo://dayscore ou cardeo://import?d=…
            guard url.scheme == "cardeo" else { return }
            switch url.host() {
            case "import":
                if let code = ShareLinks.importCode(from: url), let payload = SharedPayload.decode(code) {
                    importing = ImportRequest(payload: payload)
                }
            case "card":
                pendingCardKey = url.lastPathComponent
                tab = .fitness
            case "dayscore":
                tab = .dayscore
            default:
                tab = .home
            }
        }
    }

    /// Carte du jour : la première pas encore jouée de la file du Fitness Deck.
    private var cardOfTheDay: Card? {
        TrainingDeckState(cards: DeckStore.shared.members(.fitness, of: cards, key: \.key), logs: logs,
                          raw: UserDefaults.cardeo.string(forKey: "trainingQueue") ?? "",
                          rawWeek: UserDefaults.cardeo.string(forKey: "trainingQueueWeek") ?? "").front
    }

    /// Exécute le raccourci en attente (une seule fois).
    private func handleQuickRoute() {
        guard let route = QuickRoute(rawValue: pendingRoute) else { return }
        pendingRoute = ""
        let ongoing = SessionDraft.current.flatMap { d in cards.first { $0.key == d.cardKey } }
        switch route {
        case .today:
            if let card = ongoing ?? cardOfTheDay {
                pendingCardKey = card.key
                tab = .fitness
            }
        case .freeMeal:
            tab = .food
            pendingFreeMeal = true
        case .validateSet:
            // La séance ouverte valide tout de suite ; sinon elle est rouverte et lit la demande en arrivant.
            NotificationCenter.default.post(name: QuickRoute.validateNotification, object: nil)
            if let card = ongoing {
                pendingCardKey = card.key
                tab = .fitness
            }
        }
    }

    /// Regroupe les changements qui arrivent ensemble (même fraction de seconde) en un seul calcul.
    private func scheduleEvaluation() {
        evaluationTask?.cancel()
        evaluationTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            evaluateAchievements()
        }
    }

    private func evaluateAchievements() {
        let healthWeight = Health.shared.snapshot?.weights.max { $0.date < $1.date }
        let manual = weightLogs.first
        let latest: Double? = {
            switch (healthWeight, manual) {
            case let (h?, m?): return h.date > m.date ? h.kg : m.kg
            case let (h?, nil): return h.kg
            case let (nil, m?): return m.kg
            default: return nil
            }
        }()
        center.evaluate(AchievementInput(cards: cards, logs: logs, setLogs: setLogs, meals: meals,
                                         latestWeight: latest, goalWeight: goalWeight, goalProtein: goalProtein,
                                         lastNightSleep: Health.shared.snapshot?.sleepHours))
        // Après les succès (qui ajoutent leurs points bonus) : y a-t-il des points gagnés à montrer ?
        let parts = Dayscore.parts(on: .now, logs: logs, meals: meals)
        let lastToday = logs.first { Calendar.current.isDateInToday($0.date) }
        pulse.observe(parts, sessionName: lastToday?.cardName)
        flushPulse()
    }

    /// La jauge attend que l'écran soit libre : aucune page de carte, aucun succès ni bilan affiché.
    private func flushPulse() {
        pulse.flush(blocked: center.coverDepth > 0 || celebrating != nil || recap != nil)
    }

    /// Montre le succès suivant, seulement quand aucune page de carte (ni le bilan) n'est ouverte.
    private func showNextCelebration() {
        guard celebrating == nil, recap == nil, center.coverDepth == 0, !pulse.isShowing,
              !center.pending.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            guard celebrating == nil, recap == nil, center.coverDepth == 0, !pulse.isShowing else { return }
            celebrating = center.popPending()
        }
    }

    /// Première ouverture de la semaine : bilan de la semaine précédente (s'il y a quelque chose à raconter).
    private func showWeekRecapIfNeeded() {
        guard celebrating == nil, recap == nil, center.coverDepth == 0 else { return }
        let last = WeekRecap.lastWeek(cards: DeckStore.shared.members(.fitness, of: cards, key: \.key), logs: logs, setLogs: setLogs, meals: meals, weightLogs: weightLogs)
        guard last.id != recapShownWeek else { return }
        recapShownWeek = last.id
        if last.hasData { recap = last }
    }

}

/// Affiche les notifications de Cardeo en bannière même quand l'appli est au premier plan.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}


/// Pastille « séance en cours » : la carte, le chrono de la séance (ou le repos qui défile), et retour à la séance.
struct SessionPill: View {
    let card: Card
    let startedAt: Date
    let restEnd: Date?
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                Circle().fill(card.palette.b).frame(width: 8, height: 8)
                    .shadow(color: card.palette.b, radius: 4)
                    .phaseAnimator([false, true]) { dot, on in dot.opacity(on ? 1 : 0.35) }
                Text(card.name)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    if let restEnd, restEnd > ctx.date {
                        Text("Repos " + Fmt.clock(Int(restEnd.timeIntervalSince(ctx.date).rounded(.up))))
                    } else {
                        Text(Fmt.clock(max(0, Int(ctx.date.timeIntervalSince(startedAt)))))
                    }
                }
                .font(.system(size: 15, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.85))
                Image(systemName: "chevron.up")
                    .font(.system(size: 12, weight: .semibold))
                    .opacity(0.7)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(height: 44)
            .glassEffect(.regular.tint(card.palette.a.opacity(0.35)).interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Séance \(card.name) en cours, revenir à la séance")
    }
}
