import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import PhotosUI
import WidgetKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage("userName") private var userName = "Yann"
    @AppStorage("profilePhoto") private var profilePhoto = Data()
    @State private var avatarItem: PhotosPickerItem?
    @AppStorage("goalKcal") private var goalKcal = 2600
    @AppStorage("goalProtein") private var goalProtein = 160
    @AppStorage("trainingQueue", store: .cardeo) private var queueRaw = ""
    @AppStorage("goalWeight") private var goalWeight: Double = 0
    @AppStorage("goalSteps") private var goalSteps = 10_000
    @AppStorage("showRecovery") private var showRecovery = false
    @AppStorage("lastExport") private var lastExport: Double = 0
    @State private var confirmReset = false
    @State private var exportFile: BackupFile?
    @State private var exporting = false
    @State private var importing = false
    @State private var pendingImport: BackupData?
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Profil") {
                    TextField("Prénom", text: $userName)
                    PhotosPicker(selection: $avatarItem, matching: .images) {
                        HStack(spacing: 12) {
                            ProfileAvatar(name: userName, size: 32)
                            Text(profilePhoto.isEmpty ? "Ajouter une photo de profil" : "Changer la photo de profil")
                        }
                    }
                    if !profilePhoto.isEmpty {
                        Button("Retirer la photo", role: .destructive) { profilePhoto = Data() }
                    }
                }
                .onChange(of: avatarItem) { _, item in
                    guard let item else { return }
                    Task {
                        if let data = try? await item.loadTransferable(type: Data.self),
                           let photo = ProfileAvatar.prepare(data) {
                            profilePhoto = photo
                        }
                        avatarItem = nil
                    }
                }
                Section("Objectif de pas") {
                    Stepper(value: $goalSteps, in: 2_000...30_000, step: 500) {
                        HStack {
                            Text("Pas par jour")
                            Spacer()
                            Text(goalSteps.formatted(.number.locale(Theme.fr))).monospacedDigit().foregroundStyle(Theme.secondary)
                        }
                    }
                }
                Section("Objectifs nutrition") {
                    Stepper(value: $goalKcal, in: 1200...5000, step: 50) {
                        HStack {
                            Text("Calories")
                            Spacer()
                            Text("\(goalKcal) kcal").monospacedDigit().foregroundStyle(Theme.secondary)
                        }
                    }
                    Stepper(value: $goalProtein, in: 40...300, step: 5) {
                        HStack {
                            Text("Protéines")
                            Spacer()
                            Text("\(goalProtein) g").monospacedDigit().foregroundStyle(Theme.secondary)
                        }
                    }
                    Stepper(value: $goalWeight, in: 0...200, step: 0.5) {
                        HStack {
                            Text("Poids visé")
                            Spacer()
                            Text(goalWeight == 0 ? "—" : "\(Fmt.weight(goalWeight)) kg").monospacedDigit().foregroundStyle(Theme.secondary)
                        }
                    }
                }
                Section {
                    if Health.shared.connected {
                        Label("Apple Santé connectée", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Theme.positive)
                        Button("Relire maintenant") { Task { await Health.shared.refresh(force: true) } }
                    } else {
                        Button("Connecter Apple Santé") { Task { await Health.shared.connect() } }
                    }
                    Toggle("Afficher la récupération", isOn: $showRecovery)
                        // L'accent global de l'app est blanc : sans cette teinte, l'interrupteur activé
                        // devient une pastille toute blanche où l'on ne voit plus le bouton.
                        .tint(Theme.positive)
                } header: {
                    Text("Apple Santé")
                } footer: {
                    Text("La récupération (sommeil, VFC, fréquence cardiaque au repos) s’affiche sur l’écran Dayscore si tu l’actives. Cardeo lit seulement : rien n’est écrit dans Santé. Pour changer les autorisations : Réglages › Santé › Accès aux données › Cardeo.")
                }
                Section {
                    Button {
                        do {
                            exportFile = BackupFile(data: try Backup.make(context))
                            exporting = true
                        } catch {
                            message = "Export impossible : \(error.localizedDescription)"
                        }
                    } label: {
                        Label("Exporter mes données", systemImage: "square.and.arrow.up")
                    }
                    Button { importing = true } label: {
                        Label("Importer une sauvegarde", systemImage: "square.and.arrow.down")
                    }
                } header: {
                    Text("Sauvegarde")
                } footer: {
                    Text((lastExport > 0
                          ? "Dernier export : " + Date(timeIntervalSince1970: lastExport).formatted(.dateTime.day().month(.wide).year().locale(Theme.fr)) + ". "
                          : "")
                         + "Enregistre le fichier dans iCloud Drive : tu retrouveras tout ton historique sur un autre iPhone.")
                }
                Section {
                    // Fait apparaître une carte Joker tout de suite, sur le dessus du Fitness Deck.
                    Button {
                        JokerCenter.shared.forceDraw()
                        message = "Une carte Joker t’attend sur le dessus du Fitness Deck."
                    } label: {
                        Label("Faire apparaître un Joker", systemImage: "suit.spade.fill")
                    }
                } header: {
                    Text("Carte Joker")
                } footer: {
                    Text("Un défi surprise, valable jusqu’à minuit, en plus des Jokers tirés au sort chaque semaine.")
                }
                Section {
                    Button("Remettre le deck dans l’ordre de départ") { queueRaw = "" }
                } footer: {
                    Text("Tes données restent sur cet iPhone. Elles sont incluses dans la sauvegarde iCloud de l’appareil.")
                }
                // Remise à zéro de tout ce qui a été enregistré sur toi.
                Section {
                    Button(role: .destructive) { confirmReset = true } label: {
                        Label("Réinitialiser toutes mes données", systemImage: "arrow.counterclockwise")
                    }
                } header: {
                    Text("Réinitialiser")
                } footer: {
                    Text("Efface séances, séries et records, repas notés, pesées saisies, succès, défis Joker et Dayscore. "
                         + "Tes cartes, tes recettes et tes objectifs sont conservés. Pense à exporter une sauvegarde avant.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(AuroraBackground())
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
            .fileExporter(isPresented: $exporting, document: exportFile, contentType: .json,
                          defaultFilename: Backup.filename()) { result in
                if case .success = result {
                    lastExport = Date.now.timeIntervalSince1970
                    message = "Sauvegarde enregistrée."
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                guard case .success(let url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                do {
                    pendingImport = try Backup.read(try Data(contentsOf: url))
                } catch {
                    message = "Ce fichier n’est pas une sauvegarde Cardeo."
                }
            }
            .confirmationDialog("Remplacer toutes tes données par cette sauvegarde ?",
                                isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }),
                                titleVisibility: .visible, presenting: pendingImport) { backup in
                Button("Remplacer mes données", role: .destructive) {
                    do {
                        try Backup.restore(backup, into: context)
                        message = "Sauvegarde importée : \(backup.sessions.count) séances, \(backup.cards.count) cartes."
                    } catch {
                        message = "Import impossible : \(error.localizedDescription)"
                    }
                    pendingImport = nil
                }
            } message: { backup in
                Text("Sauvegarde du " + backup.exportedAt.formatted(.dateTime.day().month(.wide).year().locale(Theme.fr))
                     + ". Les cartes, séances et repas actuels de cet iPhone seront remplacés.")
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            }
            .confirmationDialog("Réinitialiser toutes tes données ? Séances, repas, pesées, succès et Dayscore seront effacés. C’est définitif.",
                                isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Tout réinitialiser", role: .destructive) {
                    try? context.delete(model: SessionLog.self)
                    try? context.delete(model: MealLog.self)
                    try? context.delete(model: SetLog.self)
                    try? context.delete(model: WeightLog.self)
                    try? context.save()
                    // Succès, défis Joker relevés, points bonus et séance en cours : tout repart de zéro.
                    AchievementCenter.shared.reset()
                    JokerCenter.shared.resetHistory()
                    Dayscore.resetBonus()
                    SessionDraft.clear()
                    // Les decks repartent de leur ordre de départ, sans carte jouée ni plat mangé.
                    queueRaw = ""
                    for key in ["trainingQueueWeek", "mealQueue", "mealSettled"] {
                        UserDefaults.standard.removeObject(forKey: key)
                        UserDefaults.cardeo.removeObject(forKey: key)
                    }
                    WidgetCenter.shared.reloadAllTimelines()
                    message = "Toutes tes données ont été réinitialisées."
                }
            }
        }
    }
}
