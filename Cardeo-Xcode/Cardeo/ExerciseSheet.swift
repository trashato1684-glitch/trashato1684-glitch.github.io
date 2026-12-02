import SwiftUI
import SwiftData
import UIKit
import PhotosUI

// MARK: - Fiche exercice (séries, chrono de repos)

struct ExerciseSheet: View {
    let block: ProgramBlock
    let number: Int
    let palette: CardPalette
    let done: [PersistentIdentifier: Set<Int>]
    let restEnd: Date?
    let restTotal: Double
    let toggle: (Exercise, Int) -> Void
    let skipRest: () -> Void
    let edit: (Exercise) -> Void
    let isCardio: Bool
    /// Nom de l'exercice suivant (nil si c'est le dernier).
    let nextName: String?
    let goNext: () -> Void
    /// Meilleur 1RM estimé avant la séance, par exercice (absent = pas encore d'historique).
    var bestBefore: [PersistentIdentifier: Double] = [:]

    @Environment(\.dismiss) private var dismiss
    /// Exercice du superset dont la photo est ouverte en grand (un seul à la fois).
    @State private var expanded: PersistentIdentifier?
    /// Photo affichée en plein écran.
    @State private var fullPhoto: UIImage?

    private var blockDone: Bool {
        block.members.allSatisfy { m in
            !m.sets.isEmpty && (done[m.persistentModelID]?.count ?? 0) >= m.sets.count
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                if !block.isSuperset, let first = block.members.first {
                    photo(first)
                } else {
                    VStack(spacing: 8) {
                        ForEach(block.members, id: \.persistentModelID) { m in
                            let isOpen = expanded == m.persistentModelID
                            VStack(spacing: 10) {
                                HStack(spacing: 12) {
                                    thumb(m)
                                    Text(m.name)
                                        .font(.system(size: 16))
                                        .multilineTextAlignment(.leading)
                                    Spacer()
                                    Button("Modifier") { edit(m) }
                                        .buttonStyle(.glass)
                                }
                                .contentShape(Rectangle())
                                // Toucher l'exercice : sa photo s'ouvre en grand juste dessous (et se referme).
                                .onTapGesture {
                                    withAnimation(Motion.standard) { expanded = isOpen ? nil : m.persistentModelID }
                                }
                                if isOpen {
                                    photo(m)
                                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                                }
                            }
                            .padding(10)
                            .glassPanel(radius: Theme.panelRadius)
                        }
                    }
                    .sensoryFeedback(Haptic.change, trigger: expanded)
                }
                HStack(spacing: 10) {
                    restTile
                    StatTile(label: block.isSuperset ? "Tours" : "Séries", value: "\(rounds)")
                }
                // Dernière fois, record et charge proposée pour aujourd'hui.
                ForEach(block.members, id: \.persistentModelID) { m in
                    if block.isSuperset {
                        Text(m.name)
                            .font(Typo.label)
                            .foregroundStyle(Theme.secondary)
                            .padding(.bottom, -6)
                    }
                    ExerciseHistoryCard(exercise: m, palette: palette, isCardio: isCardio)
                }
                setsTable
                if blockDone {
                    Button { goNext() } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                            VStack(alignment: .leading, spacing: 0) {
                                Text(nextName == nil ? "Dernier exercice terminé" : "Exercice suivant")
                                    .font(.system(size: 17, weight: .semibold))
                                Text(nextName ?? "Retour à la séance")
                                    .font(.system(size: 13))
                                    .opacity(0.8)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "arrow.right")
                        }
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                    }
                    .buttonStyle(.glass)
                    .tint(palette.b)
                    .controlSize(.large)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .sensoryFeedback(Haptic.action, trigger: blockDone)
                }
                if !block.isSuperset, let first = block.members.first {
                    Button { edit(first) } label: {
                        Label("Modifier", systemImage: "pencil")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
            }
            .padding(20)
        }
        .background(AuroraBackground(colors: palette.aurora).opacity(0.9))
        .animation(Motion.standard, value: blockDone)
        // Photo en plein écran : toucher pour fermer, pincer pour zoomer.
        .fullScreenCover(isPresented: Binding(get: { fullPhoto != nil }, set: { if !$0 { fullPhoto = nil } })) {
            if let fullPhoto { PhotoViewer(image: fullPhoto) }
        }
    }

    private var rounds: Int { block.members.map(\.sets.count).max() ?? 0 }

    private var header: some View {
        HStack(spacing: 12) {
            Text(block.isSuperset ? "Superset" : "\(number)")
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, block.isSuperset ? 12 : 0)
                .frame(minWidth: 34, minHeight: 34)
                .glassEffect(.regular, in: .capsule)
            Text(block.isSuperset ? "Bloc \(number)" : (block.members.first?.name ?? ""))
                .font(Typo.title(26))
                .tracking(Typo.tracking(26))
                .lineLimit(2)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.glass)
            .accessibilityLabel("Fermer")
        }
    }

    @ViewBuilder
    private func photo(_ e: Exercise) -> some View {
        if let image = PhotoCache.image(for: e) {
            // Grande photo, entière (sans recadrage) ; la toucher l'ouvre en plein écran.
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: 340)
                .clipShape(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture { fullPhoto = image }
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("Agrandir la photo de \(e.name)")
        } else {
            VStack(spacing: 6) {
                Image(systemName: "camera")
                    .font(.system(size: 22, weight: .light))
                Text("Pas encore de photo")
                    .font(.system(size: 13))
            }
            .foregroundStyle(Theme.secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 100)
            .overlay(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
        }
    }

    @ViewBuilder
    private func thumb(_ e: Exercise) -> some View {
        if let image = PhotoCache.image(for: e) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
        } else {
            Image(systemName: "figure.strengthtraining.traditional")
                .frame(width: 44, height: 44)
                .glassEffect(.regular, in: .rect(cornerRadius: Theme.smallRadius))
        }
    }

    private var restTile: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            let left = restEnd.map { $0.timeIntervalSince(ctx.date) } ?? 0
            let running = left > 0
            let fill = running ? 1 - left / max(1, restTotal) : 0
            ZStack(alignment: .bottomLeading) {
                GeometryReader { g in
                    VStack {
                        Spacer(minLength: 0)
                        Rectangle()
                            .fill(LinearGradient(colors: [palette.b.opacity(0.55), .white.opacity(0.18)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(height: g.size.height * fill)
                            .animation(.linear(duration: 0.25), value: fill)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(running ? "Repos en cours" : (block.isSuperset ? "Pause après le superset" : "Temps de pause"))
                        .font(Typo.label)
                        .foregroundStyle(Theme.secondary)
                    Text(running ? Fmt.clock(Int(left.rounded(.up))) : Fmt.rest(block.rest))
                        .font(Typo.metric(30))
                        .contentTransition(.numericText(countsDown: true))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                if running {
                    Button("Passer") { skipRest() }
                        .font(.system(size: 12, weight: .medium))
                        .buttonStyle(.glass)
                        .controlSize(.mini)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(8)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 78)
            .clipShape(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous))
            .glassPanel(radius: Theme.panelRadius, tint: running ? palette.a : nil)
        }
    }

    /// Série validée qui dépasse le meilleur 1RM estimé de l'exercice avant la séance.
    private func beatsRecord(_ m: Exercise, _ set: PlannedSet, isOn: Bool) -> Bool {
        guard !isCardio, isOn, let best = bestBefore[m.persistentModelID] else { return false }
        return Progression.e1RM(kg: set.kg, reps: Int(Scoring.reps(set.reps))) > best + 0.01
    }

    private var setsTable: some View {
        VStack(spacing: 0) {
            HStack {
                Text(block.isSuperset ? "Exo" : "Série").frame(width: 48, alignment: .leading)
                Text(isCardio ? "Durée / dist." : "Répétitions").frame(maxWidth: .infinity, alignment: .leading)
                Text(isCardio ? "Charge" : "Poids").frame(maxWidth: .infinity, alignment: .leading)
                Text("Fait").frame(width: 44, alignment: .trailing)
            }
            .font(Typo.label)
            .foregroundStyle(Theme.secondary)
            .frame(height: 34)
            Divider().overlay(.white.opacity(0.15))
            ForEach(0..<rounds, id: \.self) { j in
                if block.isSuperset {
                    Text("Tour \(j + 1)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 10)
                }
                ForEach(Array(block.members.enumerated()), id: \.element.persistentModelID) { mi, m in
                    let sets = m.sortedSets
                    if j < sets.count {
                        let isOn = done[m.persistentModelID]?.contains(j) ?? false
                        // Record battu : cette série dépasse tout l'historique de l'exercice.
                        let isRecord = beatsRecord(m, sets[j], isOn: isOn)
                        HStack {
                            HStack(spacing: 4) {
                                Text(block.isSuperset ? "\(number)\(String(Array("abcdefgh")[min(mi, 7)]))" : "\(j + 1)")
                                if isRecord {
                                    Image(systemName: "trophy.fill")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Theme.sun)
                                        .symbolEffect(.bounce, value: isRecord)
                                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                                        .accessibilityLabel("Nouveau record")
                                }
                            }
                            .frame(width: 48, alignment: .leading)
                            .animation(Motion.bouncy, value: isRecord)
                            .sensoryFeedback(Haptic.reward, trigger: isRecord) { old, new in new && !old }
                            Text(sets[j].reps).frame(maxWidth: .infinity, alignment: .leading)
                            Text(sets[j].kg > 0 ? Fmt.weight(sets[j].kg) + (isCardio ? "" : " kg") : (isCardio ? "—" : "— kg"))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button { toggle(m, j) } label: {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(isOn ? Color.black : .white.opacity(0.35))
                                    .symbolEffect(.bounce, value: isOn)
                                    .frame(width: 40, height: 40)
                                    .background(Circle().fill(isOn ? Color.white : Color.white.opacity(0.06)))
                                    .overlay(Circle().strokeBorder(.white.opacity(isOn ? 0 : 0.5), lineWidth: 1))
                                    .scaleEffect(isOn ? 1.06 : 1)
                                    .animation(Motion.bouncy, value: isOn)
                            }
                            .buttonStyle(.plain)
                            .sensoryFeedback(Haptic.action, trigger: isOn)
                            .accessibilityLabel(isOn ? "Série validée" : "Valider la série")
                        }
                        .font(.system(size: 17, weight: .light))
                        .monospacedDigit()
                        .frame(height: 52)
                        .opacity(isOn ? 0.7 : 1)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .glassPanel()
    }
}

/// Photo d'exercice en plein écran : pincer pour zoomer, toucher pour fermer.
struct PhotoViewer: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @GestureState private var pinch: CGFloat = 1

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(scale * pinch)
                .gesture(
                    MagnifyGesture()
                        .updating($pinch) { value, state, _ in state = value.magnification }
                        .onEnded { value in
                            withAnimation(Motion.standard) { scale = min(4, max(1, scale * value.magnification)) }
                        }
                )
                .onTapGesture(count: 2) { withAnimation(Motion.standard) { scale = scale > 1 ? 1 : 2.5 } }
                .onTapGesture { dismiss() }
        }
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 40, height: 40)
            }
            .buttonStyle(.glass)
            .padding(Theme.margin)
            .accessibilityLabel("Fermer")
        }
    }
}
