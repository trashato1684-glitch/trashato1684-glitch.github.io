import SwiftUI
import SwiftData
import UIKit
import PhotosUI

// MARK: - Score de fin

/// Fin de séance, épurée : la note en grand, ce qui l'explique en trois lignes, puis Partager / Terminer.
struct ScoreView: View {
    let card: Card
    let result: SessionResult
    @Environment(\.dismiss) private var dismiss
    @State private var shownTotal = 0
    @State private var shownParts = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Eyebrow("\(card.name) · séance terminée")
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.top, 28)

                // La note, qui monte de 0 à sa valeur.
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(shownTotal)")
                        .font(Typo.display(Typo.hero))
                        .tracking(Typo.displayTracking(Typo.hero))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(shownTotal)))
                        .padding(.leading, -6)
                    Text("/100")
                        .font(Typo.metric(24))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 4)

                Text(Scoring.verdict(result.total))
                    .font(.system(size: 24, weight: .semibold))
                    .tracking(-0.4)
                Text(summary)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .monospacedDigit()
                    .padding(.top, 6)

                // Une seule ligne face à la dernière séance de la même carte.
                let compare = comparison
                HStack(spacing: 8) {
                    Image(systemName: compare.symbol)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(compare.color)
                    Text(compare.text)
                        .font(.system(size: 15, weight: .semibold))
                        .monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 10)

                if !result.records.isEmpty {
                    HStack(spacing: 10) {
                        Image(systemName: "trophy.fill")
                            .foregroundStyle(Theme.sun)
                            .symbolEffect(.bounce, value: shownParts)
                        Text(result.records.count > 1
                             ? "\(result.records.count) nouveaux records : " + result.records.joined(separator: ", ")
                             : "Nouveau record : " + result.records[0])
                            .font(.system(size: 15, weight: .semibold))
                            .lineLimit(2)
                    }
                    .padding(.top, 18)
                }

                // Ce qui fait la note : trois lignes, chacune avec son explication.
                VStack(spacing: 0) {
                    ForEach(Array(result.parts.enumerated()), id: \.element.id) { i, part in
                        partRow(part, index: i)
                        if i < result.parts.count - 1 { Divider().overlay(.white.opacity(0.1)) }
                    }
                }
                .padding(.horizontal, 16)
                .glassPanel()
                .padding(.top, 28)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(AuroraBackground(colors: card.palette.aurora))
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 10) {
                ShareActionsPanel(card: card, stats: ShareStats(result: result), compact: true)
                Button { dismiss() } label: {
                    Text("Terminer")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 8)
        }
        .interactiveDismissDisabled()
        .sensoryFeedback(Haptic.reward, trigger: shownTotal == result.total)
        .onAppear {
            withAnimation(.spring(response: 1.4, dampingFraction: 0.9).delay(0.3)) { shownTotal = result.total }
            withAnimation(Motion.gentle.delay(0.9)) { shownParts = true }
        }
    }

    /// « 52 min · 4 320 kg soulevés · 19 séries ».
    /// « +7,5 kg soulevés de plus que la dernière fois », « 4 min plus rapide que la dernière fois »…
    private var comparison: (text: String, symbol: String, color: Color) {
        guard let lastVolume = result.lastVolume else {
            return ("Première séance \(card.name) : la référence est posée.", "flag.fill", .white)
        }
        let diff = result.volume - lastVolume
        if lastVolume > 0, diff >= 1 {
            return ("+\(Fmt.weight(diff)) kg soulevés de plus que la dernière fois", "arrow.up.right", Theme.positive)
        }
        if let lastSeconds = result.lastSeconds, lastSeconds - result.seconds >= 60 {
            let minutes = (lastSeconds - result.seconds) / 60
            return ("\(minutes) min plus rapide que la dernière fois", "bolt.fill", Theme.positive)
        }
        if lastVolume > 0, diff <= -1 {
            return ("\(Fmt.weight(-diff)) kg de moins que la dernière fois", "arrow.down.right", .white.opacity(0.7))
        }
        return ("Au même niveau que la dernière fois", "equal", .white.opacity(0.7))
    }

    private var summary: String {
        var bits = ["\(max(1, result.seconds / 60)) min"]
        if result.volume > 0 { bits.append("\(Fmt.kg(result.volume)) kg soulevés") }
        bits.append("\(result.setsDone) série\(result.setsDone > 1 ? "s" : "")")
        return bits.joined(separator: " · ")
    }

    private func partRow(_ part: ScorePart, index: Int) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: part.symbol)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 34, height: 34)
                .background(Circle().fill(.white.opacity(0.12)))
            VStack(alignment: .leading, spacing: 6) {
                Text(part.label)
                    .font(.system(size: 16, weight: .semibold))
                Text(part.detail)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
                // Fine jauge blanche qui se remplit après la note.
                Capsule()
                    .fill(.white.opacity(0.14))
                    .frame(height: 3)
                    .overlay(alignment: .leading) {
                        GeometryReader { g in
                            Capsule()
                                .fill(.white)
                                .frame(width: g.size.width * (shownParts ? part.ratio : 0))
                                .animation(Motion.gentle.delay(Double(index) * 0.12), value: shownParts)
                        }
                    }
            }
            Spacer(minLength: 8)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text("\(part.points)")
                    .font(Typo.metric(26))
                    .monospacedDigit()
                Text("/\(part.max)")
                    .font(.system(size: 12, weight: .medium))
                    .opacity(0.6)
            }
        }
        .padding(.vertical, 14)
    }
}

// MARK: - Boutons de partage (fin de séance et séances passées)

struct ShareActionsPanel: View {
    /// L'autocollant (contour de carte + infos), sans fond.
    let sticker: AnyView
    /// Couleurs du fond de l'aperçu story.
    let aurora: [Color]
    /// Dégradé de la carte (ou du plat) : fond de l'image partagée quand on ne met pas de photo.
    let palette: CardPalette
    @State private var shareImage: UIImage?
    /// Image prête à partager : les résultats sur le dégradé de la carte, au format story.
    @State private var storyImage: UIImage?
    @State private var copiedSticker = false
    /// Préparation de la vidéo de story (0…1) ; nil hors préparation.
    @State private var videoProgress: Double?
    @State private var showCamera = false
    @State private var showLibrary = false
    @State private var libraryItem: PhotosPickerItem?
    @State private var storyPhoto: IdentifiedImage?
    /// Version compacte (fin de séance) : un seul bouton « Partager » qui regroupe toutes les options.
    var compact = false

    init(card: Card, stats: ShareStats, compact: Bool = false) {
        sticker = AnyView(ShareCard(card: card, stats: stats))
        aurora = card.palette.aurora
        palette = card.palette
        self.compact = compact
    }

    init(meal: Meal, date: Date) {
        sticker = AnyView(MealShareCard(meal: meal, date: date))
        aurora = meal.palette.aurora
        palette = meal.palette
    }

    var body: some View {
        Group {
            if compact { compactMenu } else { fullPanel }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { photo in storyPhoto = IdentifiedImage(photo) }
                .ignoresSafeArea()
        }
        .photosPicker(isPresented: $showLibrary, selection: $libraryItem, matching: .images)
        .onChange(of: libraryItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let photo = UIImage(data: data) {
                    storyPhoto = IdentifiedImage(photo)
                }
                libraryItem = nil
            }
        }
        .sheet(item: $storyPhoto) { wrapped in
            StoryComposerView(photo: wrapped.image, sticker: sticker, aurora: aurora) {
                showCamera = true
            }
        }
        .onAppear {
            // Image PNG transparente : seul le contour de carte et le score sont dessinés.
            let renderer = ImageRenderer(content: sticker)
            renderer.scale = 3
            renderer.isOpaque = false
            // On repasse par les données PNG pour garder la transparence au partage.
            if let png = renderer.uiImage?.pngData(), let image = UIImage(data: png) {
                shareImage = image
            }
            storyImage = StoryComposite(photo: nil, sticker: sticker, palette: palette).render()
        }
    }

    /// Un seul bouton « Partager » : image prête, photo + score, ou autocollant à coller.
    private var compactMenu: some View {
        Menu {
            // Vidéo : le dégradé de la carte bouge dans la story, comme dans l'appli.
            Button { shareVideo() } label: {
                Label("Partager en vidéo", systemImage: "play.rectangle")
            }
            Button {
                if let image = storyImage ?? shareImage { ShareSheet.present([image]) }
            } label: {
                Label("Partager une image fixe", systemImage: "photo")
            }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { showCamera = true } label: {
                    Label("Photo + score (appareil photo)", systemImage: "camera")
                }
            }
            Button { showLibrary = true } label: {
                Label("Photo + score (photothèque)", systemImage: "photo.on.rectangle")
            }
        } label: {
            Group {
                if let videoProgress {
                    HStack(spacing: 8) {
                        ProgressView(value: videoProgress)
                            .progressViewStyle(.circular)
                            .tint(.white)
                        Text("Vidéo… \(Int(videoProgress * 100)) %")
                            .monospacedDigit()
                    }
                } else {
                    Label("Partager", systemImage: "square.and.arrow.up")
                }
            }
            .font(.system(size: 17, weight: .semibold))
            .frame(maxWidth: .infinity)
            .frame(height: 48)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .disabled(videoProgress != nil)
    }

    /// Fabrique la vidéo (quelques secondes), puis ouvre le partage.
    private func shareVideo() {
        guard videoProgress == nil else { return }
        videoProgress = 0
        Task { @MainActor in
            let url = await StoryVideo.make(sticker: sticker, palette: palette) { p in videoProgress = p }
            videoProgress = nil
            if let url { ShareSheet.present([url]) }
        }
    }

    private var fullPanel: some View {
        VStack(spacing: 10) {
            // Photo en fond + résultats au premier plan, prêt pour la story.
            Menu {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { showCamera = true } label: {
                        Label("Prendre une photo", systemImage: "camera")
                    }
                }
                Button { showLibrary = true } label: {
                    Label("Choisir dans Photos", systemImage: "photo.on.rectangle")
                }
            } label: {
                Label("Photo + score pour ma story", systemImage: "camera.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            if shareImage != nil {
                HStack(spacing: 10) {
                    // Partage l'image elle-même (et non un fichier) : Instagram l'accepte.
                    // Sans photo, les résultats sont posés sur le dégradé de la carte.
                    Button {
                        shareVideo()
                    } label: {
                        Label(videoProgress.map { "Vidéo… \(Int($0 * 100)) %" } ?? "Partager", systemImage: "square.and.arrow.up")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
            }
        }
    }
}

// MARK: - Carte déjà jouée cette semaine

/// Carte grise : on retrouve les résultats de la dernière séance et on peut les partager.
struct PlayedCardView: View {
    let card: Card
    let log: SessionLog

    var body: some View {
        let stats = ShareStats(log: log)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Eyebrow(card.categoryKind.label)
                    Spacer()
                    Label("Faite \(Fmt.weekday(log.date))", systemImage: "checkmark")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .glassEffect(.regular, in: .capsule)
                }
                .padding(.top, 20)
                .reveal(0)

                Text(card.name)
                    .font(Typo.display(Typo.large))
                    .tracking(Typo.displayTracking(Typo.large))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .reveal(1)

                ZStack {
                    Circle()
                        .stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [1, 6]))
                    Circle()
                        .trim(from: 0, to: Double(log.score) / 100)
                        .stroke(LinearGradient(colors: [card.palette.b, .white], startPoint: .top, endPoint: .bottom),
                                style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .shadow(color: card.palette.b, radius: 8)
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("\(log.score)")
                                .font(Typo.metric(80))
                                .tracking(Typo.displayTracking(80))
                                .monospacedDigit()
                            Text("/ 100")
                                .font(.system(size: 13, weight: .medium))
                                .opacity(0.7)
                        }
                        Text(Scoring.verdict(log.score))
                            .font(.system(size: 16, weight: .regular))
                    }
                }
                .frame(width: 210, height: 210)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                .glassPanel(radius: Theme.panelRadius, tint: card.palette.a)
                .reveal(2)

                HStack(spacing: 10) {
                    if card.isRest {
                        StatTile(label: "Temps", value: "\(max(1, stats.seconds / 60))", unit: "min", tint: card.palette.a)
                        StatTile(label: "Étapes", value: "\(stats.setsDone)", unit: "/\(stats.setsTotal)", tint: card.palette.a)
                    } else {
                        StatTile(label: "Poids déplacé", value: Fmt.kg(stats.volume), unit: "kg", tint: card.palette.a)
                        StatTile(label: "Temps total", value: "\(stats.seconds / 60)", unit: "min",
                                 note: "\(stats.setsDone)/\(stats.setsTotal) séries validées", tint: card.palette.a)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .reveal(3)

                Text("La carte revient lundi avec le nouveau deck.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                    .reveal(4)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 200)
        }
        .scrollIndicators(.hidden)
        .background(AuroraBackground(colors: card.palette.aurora))
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            ShareActionsPanel(card: card, stats: stats)
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, 8)
        }
    }
}
