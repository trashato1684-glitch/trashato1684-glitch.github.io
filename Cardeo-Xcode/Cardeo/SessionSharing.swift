import SwiftUI
import SwiftData
import UIKit
import PhotosUI

/// Ce qui s'affiche sur l'image de partage : une séance qui vient de se terminer ou déjà enregistrée.
struct ShareStats {
    let total: Int
    let volume: Double
    let seconds: Int
    let setsDone: Int
    let setsTotal: Int
    let date: Date

    init(result: SessionResult, date: Date = .now) {
        total = result.total
        volume = result.volume
        seconds = result.seconds
        setsDone = result.setsDone
        setsTotal = result.setsTotal
        self.date = date
    }

    init(log: SessionLog) {
        total = log.score
        volume = log.volume
        seconds = log.durationSeconds
        setsDone = log.setsDone
        setsTotal = log.setsTotal
        date = log.date
    }
}

// MARK: - Story : photo + score

struct IdentifiedImage: Identifiable {
    let id = UUID()
    let image: UIImage
    init(_ image: UIImage) { self.image = image }
}

/// Image 9:16 (1080 × 1920) : la photo remplit le fond, la carte de score est posée par-dessus.
/// Sans photo, c'est le dégradé de la carte (ou du plat) qui sert de fond.
struct StoryComposite: View {
    let photo: UIImage?
    let sticker: AnyView
    var palette: CardPalette? = nil
    /// Instant du dégradé (vidéo de partage).
    var time: Double? = nil
    static let size = CGSize(width: 405, height: 720)

    var body: some View {
        ZStack {
            if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .frame(width: Self.size.width, height: Self.size.height)
                    .clipped()
                // Léger voile pour que le texte blanc reste lisible sur une photo claire.
                LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.35), .black.opacity(0.15)],
                               startPoint: .top, endPoint: .bottom)
            } else if let palette {
                CardGradient(palette: palette, animated: false, time: time)
                // Voile léger : le score blanc ressort sur les couleurs claires.
                LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.25)],
                               startPoint: .top, endPoint: .bottom)
            } else {
                Theme.ink
            }
            sticker
                .scaleEffect(0.7)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
    }

    @MainActor
    func render() -> UIImage? {
        let renderer = ImageRenderer(content: self)
        renderer.scale = 1080 / Self.size.width
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

struct StoryComposerView: View {
    let photo: UIImage
    let sticker: AnyView
    let aurora: [Color]
    var retake: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var rendered: UIImage?
    @State private var saved = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                StoryComposite(photo: photo, sticker: sticker)
                    .scaleEffect(previewScale)
                    .frame(width: StoryComposite.size.width * previewScale,
                           height: StoryComposite.size.height * previewScale)
                    .clipShape(.rect(cornerRadius: 24, style: .continuous))
                    .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
                    .frame(maxHeight: .infinity)

                HStack(spacing: 10) {
                    Button {
                        if let rendered {
                            UIImageWriteToSavedPhotosAlbum(rendered, nil, nil, nil)
                            saved = true
                        }
                    } label: {
                        Label(saved ? "Enregistrée" : "Enregistrer",
                              systemImage: saved ? "checkmark" : "square.and.arrow.down")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    .sensoryFeedback(Haptic.action, trigger: saved)

                    Button {
                        if let rendered { ShareSheet.present([rendered]) }
                    } label: {
                        Label("Partager", systemImage: "square.and.arrow.up")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
                .disabled(rendered == nil)
            }
            .padding(20)
            .background(AuroraBackground(colors: aurora))
            .navigationTitle("Ma story")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Fermer") { dismiss() }
                }
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { retake() }
                        } label: {
                            Image(systemName: "camera.rotate")
                        }
                    }
                }
            }
        }
        .onAppear {
            rendered = StoryComposite(photo: photo, sticker: sticker).render()
        }
    }

    private var previewScale: CGFloat { 0.78 }
}

/// Appareil photo du système (UIImagePickerController).
struct CameraPicker: UIViewControllerRepresentable {
    var onPick: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.dismiss()
            // On attend la fermeture de l'appareil photo avant d'ouvrir l'aperçu.
            if let image = info[.originalImage] as? UIImage {
                let onPick = parent.onPick
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { onPick(image) }
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// MARK: - Feuille de partage iOS

/// Ouvre la feuille de partage système directement depuis l'écran affiché.
enum ShareSheet {
    @MainActor
    static func present(_ items: [Any]) {
        guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }),
              var top = scene.keyWindow?.rootViewController else { return }
        while let presented = top.presentedViewController { top = presented }
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.popoverPresentationController?.sourceView = top.view
        top.present(controller, animated: true)
    }
}

// MARK: - Carte de partage

/// Autocollant transparent pour les stories : un contour en forme de carte, le score et les stats.
/// Aucun fond : on met sa propre photo derrière dans Instagram. 360 × 450 pt, rendu en 1080 × 1350.
struct ShareCard: View {
    let card: Card
    let stats: ShareStats

    var body: some View {
        VStack(spacing: 14) {
            // Marque centrée au-dessus de la carte.
            Text("CARDEO")
                .font(.system(size: 17, weight: .heavy))
                .tracking(6)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.45), radius: 6, y: 1)

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(card.categoryKind.label.uppercased())
                        .font(.system(size: 12, weight: .bold))
                        .tracking(1.6)
                    Spacer()
                    // Icône de la carte à la place de la date.
                    Image(systemName: MotifKind.of(card).symbol)
                        .font(.system(size: 22, weight: .semibold))
                }
                Spacer()
                Text(card.name)
                    .font(Typo.display(60))
                    .tracking(Typo.displayTracking(60))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(stats.total)")
                        .font(.system(size: 104, weight: .medium))
                        .tracking(-4)
                    Text("/100")
                        .font(.system(size: 22, weight: .semibold))
                }
                Text(Scoring.verdict(stats.total))
                    .font(.system(size: 18, weight: .semibold))
                Rectangle()
                    .fill(.white)
                    .frame(height: 2)
                    .padding(.vertical, 16)
                HStack(alignment: .top) {
                    if card.isRest {
                        stat("Temps", "\(max(1, stats.seconds / 60))", "min")
                        stat("Étapes", "\(stats.setsDone)", "/\(stats.setsTotal)")
                    } else {
                        stat("Poids déplacé", Fmt.kg(stats.volume), "kg")
                        stat("Temps", "\(stats.seconds / 60)", "min")
                        stat("Séries", "\(stats.setsDone)", "/\(stats.setsTotal)")
                    }
                }
            }
            .foregroundStyle(.white)
            // Ombre douce : le texte reste lisible quelle que soit la photo derrière.
            .shadow(color: .black.opacity(0.45), radius: 6, y: 1)
            .padding(28)
            .frame(width: 360, height: 430)
            .overlay(
                RoundedRectangle(cornerRadius: 36, style: .continuous)
                    .strokeBorder(.white, lineWidth: 4)
                    .shadow(color: .black.opacity(0.35), radius: 5)
                    .padding(6)
            )
        }
        .padding(.top, 6)
    }

    private func stat(_ label: String, _ value: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 11, weight: .bold))
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value).font(.system(size: 28, weight: .semibold))
                Text(unit).font(.system(size: 12, weight: .bold))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Autocollant d'un plat mangé

/// Même style que la carte de séance : CARDEO au-dessus, contour de carte, infos du plat.
struct MealShareCard: View {
    let meal: Meal
    let date: Date

    var body: some View {
        VStack(spacing: 14) {
            Text("CARDEO")
                .font(.system(size: 17, weight: .heavy))
                .tracking(6)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.45), radius: 6, y: 1)

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("REPAS")
                        .font(.system(size: 12, weight: .bold))
                        .tracking(1.6)
                    Spacer()
                    // Icône du repas à la place de la date.
                    Image(systemName: "fork.knife")
                        .font(.system(size: 22, weight: .semibold))
                }
                Spacer()
                Text(meal.name)
                    .font(Typo.display(48))
                    .tracking(Typo.displayTracking(48))
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(meal.kcal)")
                        .font(.system(size: 96, weight: .medium))
                        .tracking(-4)
                    Text("kcal")
                        .font(.system(size: 22, weight: .semibold))
                }
                if let tagline = meal.tagline, !tagline.isEmpty {
                    Text(tagline)
                        .font(.system(size: 17, weight: .semibold))
                        .lineLimit(2)
                }
                Rectangle()
                    .fill(.white)
                    .frame(height: 2)
                    .padding(.vertical, 16)
                HStack(alignment: .top) {
                    stat("Protéines", meal.protein)
                    stat("Glucides", meal.carbs)
                    stat("Lipides", meal.fat)
                }
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.45), radius: 6, y: 1)
            .padding(28)
            .frame(width: 360, height: 430)
            .overlay(
                RoundedRectangle(cornerRadius: 36, style: .continuous)
                    .strokeBorder(.white, lineWidth: 4)
                    .shadow(color: .black.opacity(0.35), radius: 5)
                    .padding(6)
            )
        }
        .padding(.top, 6)
    }

    private func stat(_ label: String, _ grams: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 11, weight: .bold))
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(grams)").font(.system(size: 28, weight: .semibold))
                Text("g").font(.system(size: 12, weight: .bold))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
