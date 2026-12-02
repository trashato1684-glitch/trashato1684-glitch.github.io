import SwiftUI
import SwiftData
import UIKit
import PhotosUI

/// Un bloc du programme : un exercice seul, ou plusieurs exercices enchaînés (superset).
struct ProgramBlock: Identifiable {
    let id: PersistentIdentifier
    let members: [Exercise]
    var isSuperset: Bool { members.count > 1 }
    var rest: Int { members.last?.restSeconds ?? 90 }

    static func make(_ exercises: [Exercise]) -> [ProgramBlock] {
        var out: [ProgramBlock] = []
        for e in exercises {
            if let g = e.group, let last = out.last, last.members.first?.group == g {
                out[out.count - 1] = ProgramBlock(id: last.id, members: last.members + [e])
            } else {
                out.append(ProgramBlock(id: e.persistentModelID, members: [e]))
            }
        }
        return out
    }
}

struct SessionResult: Identifiable {
    let id = UUID()
    let parts: [ScorePart]
    let volume: Double
    let lastVolume: Double?
    /// Durée de la dernière séance de la même carte (pour « 4 min plus rapide »).
    var lastSeconds: Int? = nil
    var cardName: String = ""
    let seconds: Int
    let setsDone: Int
    let setsTotal: Int
    /// Exercices sur lesquels un record a été battu pendant la séance.
    var records: [String] = []
    var total: Int { parts.reduce(0) { $0 + $1.points } }
}

struct SessionView: View {
    let card: Card
    /// Démarre la séance dès l'ouverture (bouton « Commencer » de l'Accueil), sans passer par le programme.
    var autoStart = false
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \SessionLog.date, order: .reverse) private var logs: [SessionLog]
    @Query(sort: \SetLog.date, order: .reverse) private var setLogs: [SetLog]

    @State private var done: [PersistentIdentifier: Set<Int>] = [:]
    @State private var startedAt: Date?
    @State private var opened: Exercise?
    @State private var editing: Exercise?
    @State private var addingExercise = false
    @State private var restEnd: Date?
    @State private var restTotal: Double = 90
    @State private var rests = 0
    @State private var shortRests = 0
    @State private var restFinished = 0
    /// Tic-tac des 3 dernières secondes de repos.
    @State private var restTicks = 0
    @State private var restTask: Task<Void, Never>?
    @State private var result: SessionResult?
    /// Corbeille touchée après au moins une série : on confirme avant d'effacer la séance.
    @State private var confirmingDelete = false
    @State private var editingProgram = false
    /// Série validée : un éclat de lumière traverse le fond (compteur qui déclenche l'effet).
    @State private var setFlash = 0
    /// Record battu pendant la séance : moment doré plein écran.
    @State private var record: RecordMoment?
    /// Meilleur 1RM estimé déjà célébré aujourd'hui, par exercice (pour ne fêter qu'un vrai nouveau record).
    @State private var celebratedBest: [String: Double] = [:]
    /// Exercice choisi en glissant (index du bloc) ; nil = on suit l'ordre du programme.
    @State private var focusBlock: Int?
    /// Sens du dernier glissement, pour que l'exercice entre du bon côté.
    @State private var swipeForward = true
    /// Dernière série validée, annulable quelques secondes (bandeau « Série validée · Annuler »).
    @State private var undo: UndoItem?
    @State private var undoToken = 0
    /// Charge modifiée avec −/+ (déclenche une petite vibration).
    @State private var loadNudges = 0
    /// Photo d'exercice ouverte en plein écran depuis l'écran de séance.
    @State private var fullPhoto: UIImage?
    /// Conseils de charge déjà calculés (voir loadHint).
    @State private var hintCache = HintCache()
    /// Hauteur du bloc « Série · répétitions · charge » : la vignette prend exactement cette taille.
    @State private var setBlockHeight: CGFloat = 76

    struct UndoItem: Equatable {
        let token: Int
        let exercise: PersistentIdentifier
        let index: Int
        let restEndBefore: Date?
        let restsBefore: Int
        let shortRestsBefore: Int
    }

    private var exercises: [Exercise] { card.sortedExercises }
    private var blocks: [ProgramBlock] { ProgramBlock.make(exercises) }
    private var totalSets: Int { exercises.reduce(0) { $0 + $1.sets.count } }
    private var doneSets: Int { done.values.reduce(0) { $0 + $1.count } }

    private var volume: Double {
        exercises.reduce(0) { sum, e in
            let marks = done[e.persistentModelID] ?? []
            return sum + e.sortedSets.enumerated().reduce(0) { s, pair in
                marks.contains(pair.offset) ? s + Scoring.reps(pair.element.reps) * pair.element.kg : s
            }
        }
    }

    private func isDone(_ e: Exercise) -> Bool {
        !e.sets.isEmpty && (done[e.persistentModelID]?.count ?? 0) >= e.sets.count
    }

    var body: some View {
        // Avant de commencer : la carte seule (nom, dernière fois, objectif du jour). Dès « Démarrer la séance » :
        // la carte s'envole vers le haut et l'écran de séance monte à sa place, sur le même fond.
        let progress = totalSets > 0 ? Double(doneSets) / Double(totalSets) : 0
        ZStack {
            // Un seul fond pour les deux écrans : il ne clignote pas pendant le passage.
            // Pendant la séance, les couleurs s'intensifient à chaque série validée.
            AuroraBackground(colors: card.palette.aurora, glow: startedAt == nil ? 1 : 0.8 + 0.4 * progress)
                .animation(.easeInOut(duration: 1.2), value: doneSets)
            if startedAt == nil {
                planView.transition(.asymmetric(
                    insertion: .opacity,
                    removal: .modifier(active: StartLift(offset: -90, blur: 14, scale: 0.94, opacity: 0),
                                       identity: StartLift())))
            } else {
                liveView.transition(.asymmetric(
                    insertion: AnyTransition.modifier(active: StartLift(offset: 60, blur: 10, scale: 1, opacity: 0),
                                                      identity: StartLift())
                        .animation(Motion.hero.delay(0.12)),
                    removal: .opacity))
            }
        }
        .animation(Motion.hero, value: startedAt != nil)
        .sensoryFeedback(Haptic.action, trigger: startedAt != nil) { _, started in started }
        .toolbar(.hidden, for: .tabBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Ajouter un exercice / réorganiser le programme, regroupés en haut à droite.
            // Pendant la séance, tout passe par la ligne « Exercice x sur y » : un seul accès.
            ToolbarItem(placement: .topBarTrailing) {
                if let startedAt {
                    // Séance en cours : le temps, sur la même ligne et à la même hauteur que le ✕.
                    LiveClock(start: startedAt, color: card.palette.b)
                } else {
                Menu {
                    Button { addingExercise = true } label: {
                        Label("Ajouter un exercice", systemImage: "plus")
                    }
                    Button { editingProgram = true } label: {
                        Label("Modifier le programme", systemImage: "list.bullet")
                    }
                    if let url = ShareLinks.webURL(SharedPayload(card: card)) {
                        ShareLink(item: url,
                                  subject: Text("\(card.name) · Cardeo"),
                                  message: Text("Je te partage ma carte « \(card.name) » sur Cardeo")) {
                            Label("Partager la carte", systemImage: "square.and.arrow.up")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("Options du programme")
                }
            }
        }
        .fullScreenCover(isPresented: Binding(get: { fullPhoto != nil }, set: { if !$0 { fullPhoto = nil } })) {
            if let fullPhoto { PhotoViewer(image: fullPhoto) }
        }
        .sheet(item: $opened) { exercise in
            exerciseSheet(for: exercise)
        }
        .sheet(item: $editing) { exercise in
            ExerciseEditor(card: card, exercise: exercise)
        }
        .sheet(isPresented: $addingExercise) {
            ExerciseEditor(card: card, exercise: nil)
        }
        .sheet(isPresented: $editingProgram) {
            NavigationStack {
                ProgramEditorView(card: card)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Fermer") { editingProgram = false }
                        }
                    }
            }
        }
        .alert("Supprimer la séance ?", isPresented: $confirmingDelete) {
            Button("Supprimer", role: .destructive) { deleteSession() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Rien ne sera enregistré : ni historique, ni points, ni records.")
        }
        .sheet(item: $result, onDismiss: { dismiss() }) { r in
            ScoreView(card: card, result: r)
        }
        .sensoryFeedback(Haptic.action, trigger: restFinished)
        .sensoryFeedback(Haptic.tick, trigger: restTicks)
        // Séance en cours : reprise à l'ouverture, enregistrée à chaque changement.
        .onAppear {
            restoreDraft()
            // Depuis « Commencer » : directement l'écran de séance (une séance en cours reprend telle quelle).
            if autoStart && startedAt == nil { start() }
            remoteValidate()
            // Bouton « ✓ Série » de l'écran verrouillé / Dynamic Island.
            LiveSessionBridge.validate = { performValidate() }
        }
        // Bouton Action / Siri « Valider la série ».
        .onReceive(NotificationCenter.default.publisher(for: QuickRoute.validateNotification)) { _ in
            remoteValidate()
        }
        .onChange(of: done) { _, _ in persistDraft() }
        .onChange(of: startedAt) { _, _ in persistDraft() }
        .onChange(of: restEnd) { _, _ in persistDraft() }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            LiveSessionBridge.validate = nil
            restTask?.cancel()
            // Séance commencée : le repos continue sur l'écran verrouillé, on la reprendra au retour.
            if startedAt == nil { RestLive.end() }
        }
    }

    /// Fiche de l'exercice touché ; glisser à gauche / à droite passe à l'exercice suivant / précédent.
    private func exerciseSheet(for exercise: Exercise) -> some View {
        let all = blocks
        let id = exercise.persistentModelID
        let index = all.firstIndex { b in b.members.contains { $0.persistentModelID == id } } ?? 0
        return ExercisePager(count: all.count, page: index,
                             names: all.map { $0.members.map(\.name).joined(separator: " + ") },
                             colors: card.palette.aurora) { i, goTo in
            blockSheet(all, at: i, goTo: goTo)
        }
        .presentationDetents([.large])
    }

    private func blockSheet(_ all: [ProgramBlock], at index: Int, goTo: @escaping (Int) -> Void) -> ExerciseSheet {
        let block = all[index]
        return ExerciseSheet(
            block: block,
            number: index + 1,
            palette: card.palette,
            done: done,
            restEnd: restEnd,
            restTotal: restTotal,
            toggle: { e, i in toggle(e, i) },
            skipRest: { skipRest() },
            edit: { e in openEditor(e) },
            isCardio: card.categoryKind == .cardio,
            nextName: index + 1 < all.count ? all[index + 1].members.first?.name : nil,
            goNext: { goTo(index + 1) },
            bestBefore: bestBefore(for: block)
        )
    }

    /// Meilleur 1RM estimé avant cette séance, pour chaque exercice du bloc qui a un historique.
    private func bestBefore(for block: ProgramBlock) -> [PersistentIdentifier: Double] {
        var out: [PersistentIdentifier: Double] = [:]
        for m in block.members {
            if let best = Progression.bestEver(for: m.name, in: setLogs) { out[m.persistentModelID] = best }
        }
        return out
    }

    private func openEditor(_ e: Exercise) {
        opened = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { editing = e }
    }

    private func rowSubtitle(_ e: Exercise, in block: ProgramBlock, at index: Int) -> String {
        if !block.isSuperset { return "Repos \(Fmt.rest(e.restSeconds))" }
        return index < block.members.count - 1 ? "Puis enchaîner" : "Puis repos \(Fmt.rest(e.restSeconds))"
    }

    private func rowLead(block: ProgramBlock, blockIndex: Int, memberIndex: Int) -> String {
        block.isSuperset ? "\(blockIndex + 1)\(letter(memberIndex))" : "\(blockIndex + 1)"
    }

    // MARK: Haut de page

    /// En-tête avant la séance : la carte, ce qui s'est passé la dernière fois, l'objectif du jour.
    private var hero: some View {
        let suggestion = Suggest.goal(for: card)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Eyebrow(card.categoryKind.label)
                Spacer()
                CardBadge(kind: MotifKind.of(card), size: 44)
            }
            .padding(.top, 8)
            Text(card.name)
                .font(Typo.display(Typo.large))
                .tracking(Typo.displayTracking(Typo.large))
                // Un peu d'air entre le nom et la ligne de dessous (le bas des lettres ne la frôle plus).
                .padding(.bottom, -Typo.titleTrim(Typo.large))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.leading, -3)
            Text(card.subtitle)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(.white.opacity(0.8))
            Text(lastTimeLine)
                .font(Typo.label)
                .foregroundStyle(Theme.secondary)
                .padding(.top, 10)
            HStack(spacing: 12) {
                Image(systemName: suggestion.symbol)
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Objectif du jour")
                        .font(Typo.label)
                        .foregroundStyle(Theme.secondary)
                    Text(suggestion.text)
                        .font(.system(size: 16, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .glassPanel(radius: Theme.panelRadius, tint: card.palette.a)
            .padding(.top, 16)
        }
        .foregroundStyle(.white)
    }

    /// « Dernière fois : lundi · 4 320 kg · 52 min » (ou « Première séance »).
    private var lastTimeLine: String {
        guard let last = logs.first(where: { $0.cardKey == card.key }) else {
            return "Première séance avec cette carte"
        }
        var parts = ["Dernière fois : \(Fmt.weekday(last.date))"]
        if last.volume > 0 { parts.append("\(Fmt.kg(last.volume)) kg") }
        parts.append("\(last.durationSeconds / 60) min")
        return parts.joined(separator: " · ")
    }

    // MARK: Programme

    private var programList: some View {
        VStack(spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.element.id) { bi, block in
                VStack(alignment: .leading, spacing: 0) {
                    if block.isSuperset {
                        Label("Superset · pause \(Fmt.rest(block.rest)) à la fin", systemImage: "arrow.triangle.2.circlepath")
                            .font(Typo.label)
                            .foregroundStyle(Theme.secondary)
                            .padding(.top, 12)
                    }
                    ForEach(Array(block.members.enumerated()), id: \.element.persistentModelID) { mi, e in
                        Button {
                            opened = e
                        } label: {
                            exerciseRow(e, lead: rowLead(block: block, blockIndex: bi, memberIndex: mi),
                                        sub: rowSubtitle(e, in: block, at: mi))
                        }
                        .buttonStyle(.plain)
                    }
                }
                if bi < blocks.count - 1 {
                    Divider().overlay(.white.opacity(0.08))
                }
            }
            if blocks.isEmpty {
                Text("Aucun exercice. Touche + pour en ajouter.")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.secondary)
                    .padding(.vertical, 20)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .glassPanel()
    }

    private func exerciseRow(_ e: Exercise, lead: String, sub: String) -> some View {
        let finished = isDone(e)
        return HStack(spacing: 12) {
            ZStack {
                Circle().fill(finished ? Color.white : Color.white.opacity(0.08))
                if finished {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.black)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    Text(lead)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: 32, height: 32)
            .animation(Motion.bouncy, value: finished)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.name)
                    .font(.system(size: 16, weight: .medium))
                    .lineLimit(1)
                Text(sub)
                    .font(Typo.label)
                    .foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 8)
            Text(summary(e))
                .font(.system(size: 15, weight: .light))
                .monospacedDigit()
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.4))
        }
        .frame(height: 56)
        .contentShape(Rectangle())
    }

    private func summary(_ e: Exercise) -> String {
        let sets = e.sortedSets
        guard let first = sets.first else { return "0" }
        return sets.allSatisfy { $0.reps == first.reps } ? "\(sets.count) × \(first.reps)" : "\(sets.count) séries"
    }

    private func letter(_ i: Int) -> String {
        let letters = Array("abcdefgh")
        return i < letters.count ? String(letters[i]) : "\(i + 1)"
    }

    // MARK: Barre du bas

    /// Avant la séance : le bouton principal, toujours visible en bas, quelle que soit la longueur du programme.
    private var bottomBar: some View {
        Button { start() } label: {
            Label("Démarrer la séance", systemImage: "play.fill")
                .font(.system(size: 17, weight: .semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 44)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .padding(.horizontal, Theme.margin)
        .padding(.bottom, 8)
    }

    // MARK: Séance en cours (reprise)

    private func draftKey(_ e: Exercise) -> String {
        SessionDraft.key(position: e.position, name: e.name)
    }

    private func restoreDraft() {
        guard startedAt == nil, result == nil, let draft = SessionDraft.load(for: card.key) else { return }
        var restored: [PersistentIdentifier: Set<Int>] = [:]
        for e in exercises {
            if let marks = draft.done[draftKey(e)], !marks.isEmpty {
                restored[e.persistentModelID] = Set(marks)
            }
        }
        done = restored
        startedAt = draft.startedAt
        rests = draft.rests
        shortRests = draft.shortRests
        restTotal = draft.restTotal
        if let end = draft.restEnd, end > .now {
            restEnd = end
            scheduleRestEnd(at: end)
        } else {
            updateLive()
        }
    }

    private func persistDraft() {
        // Rien de commencé : pas de séance à reprendre.
        guard result == nil, startedAt != nil || doneSets > 0 else { return }
        var marks: [String: [Int]] = [:]
        for e in exercises {
            if let set = done[e.persistentModelID], !set.isEmpty { marks[draftKey(e)] = set.sorted() }
        }
        SessionDraft(cardKey: card.key, startedAt: startedAt, done: marks, rests: rests,
                     shortRests: shortRests, restEnd: restEnd, restTotal: restTotal, savedAt: .now).save()
    }

    // MARK: Actions

    private func start() {
        RestLive.prepare()
        withAnimation(Motion.standard) { startedAt = .now }
        updateLive()
    }

    /// Hors repos : le chrono de la séance reste visible hors de l'appli (écran verrouillé, Dynamic Island).
    private func updateLive() {
        guard let startedAt, result == nil else { return }
        if let end = restEnd, end > .now { return }
        RestLive.session(card: card, startedAt: startedAt,
                         exercise: currentSet?.exercise.name ?? "Toutes les séries sont validées")
    }

    private func toggle(_ e: Exercise, _ i: Int) {
        let id = e.persistentModelID
        var marks = done[id] ?? []
        if marks.contains(i) {
            marks.remove(i)
            done[id] = marks
            return
        }
        let before = (restEnd: restEnd, rests: rests, shortRests: shortRests)
        marks.insert(i)
        done[id] = marks
        undoToken += 1
        withAnimation(Motion.standard) {
            undo = UndoItem(token: undoToken, exercise: id, index: i, restEndBefore: before.restEnd,
                            restsBefore: before.rests, shortRestsBefore: before.shortRests)
        }
        if startedAt == nil { startedAt = .now }
        setFlash += 1
        checkRecord(e, i)
        guard let block = blocks.first(where: { b in b.members.contains { $0.persistentModelID == id } }) else { return }
        let roundDone = block.members.allSatisfy { m in
            i >= m.sets.count || (done[m.persistentModelID]?.contains(i) ?? false)
        }
        if roundDone { startRest(block.rest, after: block) } else { updateLive() }
    }

    /// Série plus forte que tout l'historique de l'exercice (et que les records déjà fêtés aujourd'hui) :
    /// on déclenche le moment « Nouveau record ».
    private func checkRecord(_ e: Exercise, _ i: Int) {
        let sets = e.sortedSets
        guard i < sets.count, sets[i].kg > 0 else { return }
        let reps = Int(Scoring.reps(sets[i].reps))
        let value = Progression.e1RM(kg: sets[i].kg, reps: reps)
        // Première fois sur cet exercice : pas encore de record à battre.
        guard let before = Progression.bestEver(for: e.name, in: setLogs) else { return }
        let key = Progression.key(e.name)
        guard value > max(before, celebratedBest[key] ?? 0) + 0.01 else { return }
        celebratedBest[key] = value
        withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) {
            record = RecordMoment(exercise: e.name, kg: sets[i].kg, reps: reps)
        }
    }

    private func startRest(_ seconds: Int, after block: ProgramBlock) {
        // Écran verrouillé / Dynamic Island + notification de fin.
        let all = blocks
        let i = all.firstIndex { $0.id == block.id }
        let blockDone = block.members.allSatisfy { m in
            !m.sets.isEmpty && (done[m.persistentModelID]?.count ?? 0) >= m.sets.count
        }
        var next: String? = nil
        if blockDone, let i, i + 1 < all.count {
            next = all[i + 1].members.map(\.name).joined(separator: " + ")
        }
        RestLive.prepare()
        // La série qui suit le repos (la série validée est déjà comptée) : « 100 kg × 6–8 ».
        let upcoming = currentSet.flatMap { setSummary($0.exercise, $0.index) }
        RestLive.start(card: card, exercise: block.members.map(\.name).joined(separator: " + "),
                       next: next, nextSet: upcoming, seconds: seconds, sessionStart: startedAt)
        if let end = restEnd, end > .now { shortRests += 1 }
        rests += 1
        restTotal = Double(seconds)
        let end = Date.now.addingTimeInterval(Double(seconds))
        restEnd = end
        scheduleRestEnd(at: end)
    }

    /// Repos silencieux, puis 3 petits tics avant la fin pour se préparer sans regarder l'écran.
    private func scheduleRestEnd(at end: Date) {
        restTask?.cancel()
        let seconds = max(0, Int(end.timeIntervalSinceNow.rounded()))
        restTask = Task {
            let ticks = min(3, seconds)
            try? await Task.sleep(for: .seconds(seconds - ticks))
            for _ in 0..<ticks {
                if Task.isCancelled { return }
                restTicks += 1
                try? await Task.sleep(for: .seconds(1))
            }
            if !Task.isCancelled {
                restFinished += 1
                updateLive()
            }
        }
    }

    /// Annule la dernière série validée : la série redevient à faire, et le repos qu'elle avait lancé s'arrête.
    private func undoLast() {
        guard let u = undo else { return }
        var marks = done[u.exercise] ?? []
        marks.remove(u.index)
        done[u.exercise] = marks
        if rests > u.restsBefore {
            restTask?.cancel()
            rests = u.restsBefore
            shortRests = u.shortRestsBefore
            restEnd = u.restEndBefore
            if let end = restEnd, end > .now { scheduleRestEnd(at: end) } else { restEnd = nil; updateLive() }
        }
        withAnimation(.easeOut(duration: 0.3)) { record = nil }
        withAnimation(Motion.standard) { undo = nil }
    }

    /// Validation demandée hors de l'écran (bouton Action, Siri) : valide la série en cours,
    /// ou passe le repos s'il tourne encore. Rien si la séance n'a pas commencé.
    private func remoteValidate() {
        guard QuickRoute.consumeValidate() else { return }
        performValidate()
    }

    /// Valide la série en cours, ou passe le repos s'il tourne encore. Rien si la séance n'a pas commencé.
    private func performValidate() {
        guard startedAt != nil, result == nil else { return }
        if let end = restEnd, end > .now {
            skipRest()
        } else if let s = currentSet {
            toggle(s.exercise, s.index)
        }
    }

    /// « 100 kg × 6–8 », « Poids du corps × 12 » ; en cardio, l'objectif (et la charge s'il y en a une).
    private func setSummary(_ e: Exercise, _ i: Int) -> String? {
        let sets = e.sortedSets
        guard i < sets.count else { return nil }
        let s = sets[i]
        let reps = s.reps.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "-", with: "–")
        if card.categoryKind == .cardio {
            let parts = [reps.isEmpty ? nil : reps, s.kg > 0 ? "charge \(Fmt.weight(s.kg))" : nil].compactMap { $0 }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
        let load = s.kg > 0 ? "\(Fmt.weight(s.kg)) kg" : "Poids du corps"
        return reps.isEmpty ? load : "\(load) × \(reps)"
    }

    /// Pas de réglage de la charge : 2,5 kg en muscu, 1 en cardio.
    private var loadStep: Double { card.categoryKind == .cardio ? 1 : 2.5 }

    /// −/+ sur l'écran de séance : change la charge de la série à faire et des suivantes de l'exercice.
    private func nudgeLoad(_ exercise: Exercise, from index: Int, by delta: Double) {
        let sets = exercise.sortedSets
        guard index < sets.count else { return }
        withAnimation(Motion.standard) {
            for set in sets[index...] {
                set.kg = max(0, ((set.kg + delta) * 4).rounded() / 4)
            }
        }
        try? context.save()
        loadNudges += 1
    }

    private func skipRest() {
        restTask?.cancel()
        restEnd = nil
        // Le repos s'arrête, la séance continue : on repasse au chrono de séance.
        if startedAt != nil { updateLive() } else { RestLive.end() }
    }

    private func quitWithoutSaving() {
        restTask?.cancel()
        RestLive.end()
        SessionDraft.clear()
        startedAt = nil
        dismiss()
    }

    /// Corbeille : avant la première série, la séance est effacée tout de suite (rien à perdre) ;
    /// ensuite, on confirme d'abord.
    private var trashButton: some View {
        Button {
            if doneSets > 0 { confirmingDelete = true } else { deleteSession() }
        } label: {
            Image(systemName: "trash.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.negative)
                .frame(width: 30, height: 48)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .accessibilityLabel("Supprimer la séance")
    }

    /// Séance d'essai : rien n'est enregistré (ni séance, ni séries, ni points), et un message le confirme.
    private func deleteSession() {
        quitWithoutSaving()
        AppToast.shared.show("Séance supprimée : rien n'a été enregistré", symbol: "trash")
    }

    private func finish() {
        // Aucune série validée : la séance est supprimée d'elle-même, sans confirmation, et un message le dit.
        guard doneSets > 0 else {
            quitWithoutSaving()
            AppToast.shared.show("Séance vide : rien n'a été enregistré", symbol: "trash")
            return
        }
        restTask?.cancel()
        let seconds = Int(Date.now.timeIntervalSince(startedAt ?? .now))
        let last = logs.first { $0.cardKey == card.key }
        let now = Date.now
        // Progression : meilleure série du jour contre la meilleure de la dernière séance, exercice par exercice.
        var ratios: [Double] = []
        for e in exercises {
            let marks = done[e.persistentModelID] ?? []
            guard !marks.isEmpty, let previous = Progression.sessions(for: e.name, in: setLogs).first,
                  previous.best > 0 else { continue }
            let today = e.sortedSets.enumerated()
                .filter { marks.contains($0.offset) }
                .map { Progression.e1RM(kg: $0.element.kg, reps: Int(Scoring.reps($0.element.reps))) }
                .max() ?? 0
            ratios.append(today / previous.best)
        }
        let progress = ratios.isEmpty ? nil : ratios.reduce(0, +) / Double(ratios.count) - 1
        // Records : meilleure série du jour plus forte que tout l'historique de l'exercice.
        var records: [String] = []
        for e in exercises {
            let marks = done[e.persistentModelID] ?? []
            guard !marks.isEmpty, let before = Progression.bestEver(for: e.name, in: setLogs) else { continue }
            let today = e.sortedSets.enumerated()
                .filter { marks.contains($0.offset) }
                .map { Progression.e1RM(kg: $0.element.kg, reps: Int(Scoring.reps($0.element.reps))) }
                .max() ?? 0
            if today > before + 0.01 { records.append(e.name) }
        }
        let parts = Scoring.parts(setsDone: doneSets, setsTotal: totalSets, progress: progress, records: records.count,
                                  seconds: seconds, targetMinutes: card.targetMinutes, rests: rests, shortRests: shortRests)
        let r = SessionResult(parts: parts, volume: volume, lastVolume: last?.volume, lastSeconds: last?.durationSeconds,
                              cardName: card.name, seconds: seconds,
                              setsDone: doneSets, setsTotal: totalSets, records: records)
        context.insert(SessionLog(date: now, cardKey: card.key, cardName: card.name, volume: volume,
                                  durationSeconds: seconds, setsDone: doneSets, setsTotal: totalSets, score: r.total))
        // Détail des séries validées : historique, records et suggestions de charge des prochaines fois.
        for e in exercises {
            let marks = done[e.persistentModelID] ?? []
            let sets = e.sortedSets
            for (i, set) in sets.enumerated() where marks.contains(i) {
                context.insert(SetLog(date: now, cardKey: card.key, exercise: e.name, setIndex: i,
                                      setsPlanned: sets.count, reps: Int(Scoring.reps(set.reps)), kg: set.kg))
            }
        }
        try? context.save()
        RestLive.end()
        SessionDraft.clear()
        result = r
    }
}

// MARK: - Avant la séance / séance en cours

extension SessionView {
    /// Avant de commencer : la carte (nom, dernière fois, objectif) et le programme.
    var planView: some View {
        // Seulement la carte : le programme se consulte pendant la séance (ligne « Exercice x sur y »)
        // ou se modifie depuis le menu « … ».
        hero
            .reveal(0)
            .padding(.horizontal, Theme.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .safeAreaInset(edge: .bottom) { bottomBar }
    }

    /// Prochaine série à valider : premier bloc pas terminé, tour par tour (superset : a, b, puis a, b…).
    var nextSet: (block: Int, exercise: Exercise, index: Int)? { nextSet(in: blocks) }

    /// Les blocs sont calculés une seule fois par appel (et non une fois par bloc parcouru).
    private func nextSet(in all: [ProgramBlock]) -> (block: Int, exercise: Exercise, index: Int)? {
        for bi in all.indices {
            if let s = firstUndone(in: bi, of: all) { return s }
        }
        return nil
    }

    /// Série affichée pendant la séance : celle de l'exercice choisi en glissant,
    /// sinon (ou une fois cet exercice terminé) la prochaine du programme.
    var currentSet: (block: Int, exercise: Exercise, index: Int)? {
        let all = blocks
        if let f = focusBlock, let s = firstUndone(in: f, of: all) { return s }
        return nextSet(in: all)
    }

    /// Première série pas encore validée d'un bloc, tour par tour.
    private func firstUndone(in bi: Int, of all: [ProgramBlock]) -> (block: Int, exercise: Exercise, index: Int)? {
        guard all.indices.contains(bi) else { return nil }
        let b = all[bi]
        let rounds = b.members.map { $0.sets.count }.max() ?? 0
        for r in 0..<rounds {
            for m in b.members where r < m.sets.count {
                if !(done[m.persistentModelID]?.contains(r) ?? false) { return (bi, m, r) }
            }
        }
        return nil
    }

    /// Glisser vers la gauche : exercice suivant ; vers la droite : exercice précédent.
    /// Les exercices déjà terminés sont sautés. Pendant le repos, glisser vers la gauche passe le repos.
    private func swipe(forward: Bool, resting: Bool) {
        if resting {
            if forward { skipRest() }
            return
        }
        guard let current = currentSet?.block else { return }
        let all = blocks
        let candidates = forward
            ? Array(all.indices.filter { $0 > current })
            : Array(all.indices.filter { $0 < current }.reversed())
        guard let target = candidates.first(where: { firstUndone(in: $0, of: all) != nil }) else { return }
        swipeForward = forward
        withAnimation(.smooth(duration: 0.45)) { focusBlock = target }
        updateLive()
    }

    /// « 6 à 8 répétitions », « 12 répétitions », « 1 répétition » ; un texte libre (« 20 min », « max ») tel quel.
    func repsText(_ set: PlannedSet) -> String {
        let raw = set.reps.trimmingCharacters(in: .whitespaces)
        let parts = raw.components(separatedBy: CharacterSet(charactersIn: "-–—/"))
            .flatMap { $0.components(separatedBy: " à ") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if parts.count == 2, parts.allSatisfy({ $0.allSatisfy(\.isNumber) }) {
            return "\(parts[0]) à \(parts[1]) répétitions"
        }
        if !raw.isEmpty, raw.allSatisfy(\.isNumber) {
            return raw == "1" || raw == "0" ? "\(raw) répétition" : "\(raw) répétitions"
        }
        return raw
    }

    /// Charge du jour, comparée à la dernière séance de l'exercice :
    /// « +2,5 kg vs la dernière fois », ou « Passe à 102,5 kg » quand toutes les séries avaient été validées.
    func loadHint(for e: Exercise) -> (text: String, delta: Double)? {
        // L'écran de séance se redessine chaque seconde : le conseil n'est recalculé que si
        // l'historique ou la charge prévue a changé.
        let planned = e.sets.map(\.kg).max() ?? 0
        let key = "\(e.name)|\(planned)|\(setLogs.count)|\(card.categoryKind == .cardio)"
        if let cached = hintCache.values[key] { return cached.value }
        let value = computeLoadHint(for: e)
        hintCache.values[key] = (value: value, at: .now)
        return value
    }

    private func computeLoadHint(for e: Exercise) -> (text: String, delta: Double)? {
        let sessions = Progression.sessions(for: e.name, in: setLogs)
        guard card.categoryKind != .cardio, let last = sessions.first else { return nil }
        // Exercice qui stagne : la fiche propose une autre solution que d'ajouter du poids.
        if !last.isBodyweight, let stalled = Progression.plateau(sessions, name: e.name) {
            return ("Pas de progrès depuis \(stalled) séances : ouvre la fiche pour relancer", 0)
        }
        let planned = e.sets.map(\.kg).max() ?? 0
        if planned > last.heaviest && last.heaviest > 0 {
            return ("+\(Fmt.weight(planned - last.heaviest)) kg vs la dernière fois", 0)
        }
        guard let s = Progression.suggestion(last: last, plannedKg: planned), s.delta > 0 else { return nil }
        return ("Toutes tes séries validées la dernière fois : passe à \(Fmt.weight(planned + s.delta)) kg", s.delta)
    }

    @ViewBuilder
    private func loadHintRow(_ hint: (text: String, delta: Double), exercise: Exercise) -> some View {
        // On n'augmente la charge qu'avant la première série de l'exercice.
        let canApply = hint.delta > 0 && (done[exercise.persistentModelID]?.isEmpty ?? true)
        HStack(spacing: 10) {
            let stalled = hint.text.hasPrefix("Pas de progrès")
            Image(systemName: stalled ? "pause.circle.fill" : "arrow.up.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(stalled ? Theme.sun : Theme.positive)
            Text(hint.text)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
            if canApply {
                Spacer(minLength: 4)
                Button {
                    withAnimation(Motion.standard) {
                        for set in exercise.sets where set.kg > 0 {
                            set.kg = ((set.kg + hint.delta) * 4).rounded() / 4
                        }
                    }
                    try? context.save()
                } label: {
                    Text("+\(Fmt.weight(hint.delta)) kg")
                        .font(.system(size: 14, weight: .semibold))
                        .padding(.horizontal, 4)
                }
                .buttonStyle(.glass)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .rect(cornerRadius: Theme.smallRadius))
        .transition(.blurReplace)
    }

    /// « 100 kg », « Poids du corps » ; nil quand il n'y a rien à afficher (cardio sans valeur).
    func weightText(_ set: PlannedSet) -> String? {
        if card.categoryKind == .cardio { return set.kg > 0 ? Fmt.weight(set.kg) : nil }
        return set.kg > 0 ? "\(Fmt.weight(set.kg)) kg" : "Poids du corps"
    }

    // MARK: Séance en cours

    /// Plein écran : les couleurs de la carte, qui s'intensifient à chaque série validée.
    /// En haut : le chrono en très grand (ou le repos qui défile) et l'exercice en cours.
    /// En bas : la progression par exercice, la ligne « Exercice x sur y » et les boutons.
    var liveView: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let next = currentSet
            let restLeft = restEnd.map { max(0, Int($0.timeIntervalSince(ctx.date).rounded(.up))) } ?? 0
            ZStack {
                // (Le fond aux couleurs de la carte est posé une seule fois, sous les deux écrans.)
                // Chaque série validée : un éclat de lumière aux couleurs de la carte traverse l'écran.
                SetFlash(trigger: setFlash, color: card.palette.b)
                VStack(alignment: .leading, spacing: 0) {
                    liveHeader(next: next, restLeft: restLeft)
                        .frame(maxHeight: .infinity, alignment: .top)
                    liveFooter(next: next, resting: restLeft > 0)
                        .padding(.top, 20)
                }
                .foregroundStyle(.white)
                // Une seule marge, celle du ✕ et du chrono : tout s'aligne sur les mêmes bords.
                .padding(.horizontal, Theme.margin)
                .padding(.top, 4)
                .padding(.bottom, 8)
            }
        }
        // Glisser à gauche / à droite : exercice suivant / précédent ; vers le haut : la fiche de l'exercice
        // (n'interfère pas avec les boutons).
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onEnded { value in
                    let dx = value.translation.width, dy = value.translation.height
                    // Glisser vers le haut : la fiche de l'exercice s'ouvre, comme avec la flèche en bas.
                    if dy < -70, abs(dy) > abs(dx) * 1.5 {
                        opened = currentSet?.exercise ?? blocks.last?.members.first
                        return
                    }
                    guard abs(dx) > 70, abs(dx) > abs(dy) * 1.5 else { return }
                    let resting = (restEnd ?? .distantPast) > .now
                    swipe(forward: dx < 0, resting: resting)
                }
        )
        .sensoryFeedback(Haptic.change, trigger: focusBlock)
        // Nouveau record : l'écran passe en or quelques secondes.
        .overlay {
            if let record {
                RecordMomentView(moment: record) {
                    withAnimation(.easeOut(duration: 0.4)) { self.record = nil }
                }
                .transition(.opacity.combined(with: .scale(scale: 1.06)))
                .zIndex(1)
            }
        }
        // L'écran ne se met pas en veille pendant la séance.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    /// Le temps de la séance est dans la barre du haut, à côté du ✕ ; le grand chiffre n'apparaît
    /// que pendant le repos, pour ne jamais confondre les deux.
    /// Trois zones : le nom de la carte collé au titre, les chiffres de la série au centre, les actions en bas.
    private func liveHeader(next: (block: Int, exercise: Exercise, index: Int)?, restLeft: Int) -> some View {
        let resting = restLeft > 0
        return VStack(alignment: .leading, spacing: 10) {
            Eyebrow(card.name)
                .foregroundStyle(.white.opacity(0.75))
                .padding(.top, 12)
                .reveal(0)
            // Un conteneur (et non un Group) : c'est lui qui anime le passage repos ↔ exercice.
            ZStack(alignment: .topLeading) {
                if resting {
                    // Repos : le compte à rebours en très grand.
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Repos")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.8))
                        Text(Fmt.clock(restLeft))
                            .font(Typo.display(Typo.hero))
                            .tracking(Typo.displayTracking(Typo.hero))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .contentTransition(.numericText(countsDown: true))
                            .animation(.snappy, value: restLeft)
                            .padding(.leading, -4)
                        if let next {
                            Text("Ensuite : \(next.exercise.name)")
                                .font(.system(size: 20, weight: .semibold))
                                .lineLimit(2)
                                .minimumScaleFactor(0.7)
                            // La machine ou les haltères à préparer : la photo de l'exercice suivant.
                            if let photo = PhotoCache.image(for: next.exercise) {
                                Image(uiImage: photo)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: .infinity, maxHeight: 220, alignment: .leading)
                                    .clipShape(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous))
                                    .padding(.top, 16)
                                    .contentShape(Rectangle())
                                    .onTapGesture { fullPhoto = photo }
                                    .transition(.opacity)
                                    .accessibilityLabel("Photo de \(next.exercise.name)")
                            }
                        }
                    }
                    .transition(.blurReplace)
                } else if let next {
                    // Pendant l'effort : l'exercice en grand, puis la série à faire.
                    VStack(alignment: .leading, spacing: 0) {
                        // Le nom de l'exercice, interligne resserré.
                        DisplayTitle(next.exercise.name, size: Typo.large)
                        let sets = next.exercise.sortedSets
                        if next.index < sets.count {
                            let set = sets[next.index]
                            // Le déroulé de la série, une information par ligne ;
                            // les nombres ressortent, en gras dans la typo des titres.
                            HStack(alignment: .top, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Série \(num(next.index + 1)) sur \(num(sets.count))")
                                        .foregroundStyle(.white)
                                    repsLine(set)
                                    weightLine(set, exercise: next.exercise, index: next.index)
                                }
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.85))
                                .contentTransition(.numericText())
                                .fixedSize(horizontal: true, vertical: false)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { setBlockHeight = $0 }
                                Spacer(minLength: 0)
                                // Vignette de l'exercice, juste sous son nom : carrée, exactement de la hauteur
                                // du bloc de texte (haut et bas alignés). Un toucher l'ouvre en grand.
                                if let photo = PhotoCache.image(for: next.exercise) {
                                    Color.clear
                                        .frame(width: setBlockHeight, height: setBlockHeight)
                                        .overlay {
                                            Image(uiImage: photo)
                                                .resizable()
                                                .scaledToFill()
                                        }
                                        .clipShape(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous)
                                            .strokeBorder(.white.opacity(0.35), lineWidth: 1))
                                        .contentShape(Rectangle())
                                        .onTapGesture { fullPhoto = photo }
                                        .accessibilityAddTraits(.isButton)
                                        .accessibilityLabel("Agrandir la photo de \(next.exercise.name)")
                                }
                            }
                            .padding(.top, 14)
                            // Charge du jour : progresser par rapport à la dernière séance.
                            if let hint = loadHint(for: next.exercise) {
                                loadHintRow(hint, exercise: next.exercise)
                                    .padding(.top, 12)
                            }
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                    // Nouvel exercice : il entre du côté où l'on a glissé ; même exercice : seuls les chiffres changent.
                    .id(next.exercise.persistentModelID)
                    .transition(.asymmetric(
                        insertion: .move(edge: swipeForward ? .trailing : .leading).combined(with: .opacity),
                        removal: .move(edge: swipeForward ? .leading : .trailing).combined(with: .opacity)))
                } else {
                    Text("Toutes les séries sont validées.\nBelle séance.")
                        .font(Typo.display(Typo.medium))
                        .tracking(Typo.displayTracking(Typo.medium))
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.blurReplace)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .animation(.smooth(duration: 0.6), value: resting)
            .animation(.smooth(duration: 0.6), value: doneSets)
            .reveal(1)
        }
    }

    /// Un nombre mis en avant dans une ligne : Futura Bold, un peu plus grand, en blanc franc.
    private func num(_ value: String) -> Text {
        Text(value).font(Typo.metric(25)).foregroundStyle(.white)
    }

    private func num(_ value: Int) -> Text { num("\(value)") }

    /// « 6 à 8 répétitions », « 12 répétitions » ; un texte libre (« 20 min », « max ») tel quel.
    @ViewBuilder
    private func repsLine(_ set: PlannedSet) -> some View {
        let raw = set.reps.trimmingCharacters(in: .whitespaces)
        let parts = raw.components(separatedBy: CharacterSet(charactersIn: "-–—/"))
            .flatMap { $0.components(separatedBy: " à ") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if parts.count == 2, parts.allSatisfy({ $0.allSatisfy(\.isNumber) }) {
            Text("\(num(parts[0])) à \(num(parts[1])) répétitions")
        } else if !raw.isEmpty, raw.allSatisfy(\.isNumber) {
            Text("\(num(raw)) \(raw == "1" || raw == "0" ? "répétition" : "répétitions")")
        } else if !raw.isEmpty {
            Text(raw)
        }
    }

    /// « 100 kg », « Poids du corps » ; en cardio, la charge seule quand il y en a une.
    @ViewBuilder
    private func weightLine(_ set: PlannedSet, exercise: Exercise, index: Int) -> some View {
        if set.kg > 0 || card.categoryKind != .cardio {
            HStack(spacing: 14) {
                if set.kg > 0 {
                    if card.categoryKind == .cardio {
                        Text("\(num(Fmt.weight(set.kg)))")
                    } else {
                        Text("\(num(Fmt.weight(set.kg))) kg")
                    }
                } else {
                    Text("Poids du corps")
                }
                // Changer la charge sans ouvrir la fiche : cette série et les suivantes.
                HStack(spacing: 8) {
                    loadButton("minus", label: "Baisser la charge") {
                        nudgeLoad(exercise, from: index, by: -loadStep)
                    }
                    .disabled(set.kg <= 0)
                    .opacity(set.kg <= 0 ? 0.4 : 1)
                    loadButton("plus", label: "Augmenter la charge") {
                        nudgeLoad(exercise, from: index, by: loadStep)
                    }
                }
            }
        }
    }

    private func loadButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .frame(width: 18, height: 18)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.small)
        .accessibilityLabel(label)
    }

    private func liveFooter(next: (block: Int, exercise: Exercise, index: Int)?, resting: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            // Juste après une validation : 4 secondes pour annuler une série validée trop vite.
            if undo != nil {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.positive)
                    Text("Série validée")
                        .font(.system(size: 15, weight: .semibold))
                    Spacer(minLength: 8)
                    Button("Annuler") { undoLast() }
                        .font(.system(size: 15, weight: .bold))
                        .buttonStyle(.plain)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .padding(.horizontal, 16)
                .frame(height: 44)
                .glassEffect(.regular, in: .capsule)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            blocksBar
            // Une seule ligne discrète : l'exercice en cours. La toucher ouvre directement sa fiche
            // (photo, séries) ; on glisse ensuite d'un exercice à l'autre.
            Button { opened = next?.exercise ?? blocks.last?.members.first } label: {
                HStack(spacing: 8) {
                    Group {
                        if let next {
                            HStack(spacing: 0) {
                                Text("Exercice \(next.block + 1) sur \(blocks.count) · ")
                                Text("\(doneSets)/\(totalSets) séries")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.white)
                                    .monospacedDigit()
                            }
                        } else {
                            Text("\(doneSets)/\(totalSets) séries · voir le programme")
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.up")
                        .font(.system(size: 12, weight: .semibold))
                        .opacity(0.7)
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Voir l’exercice en cours")

            HStack(spacing: 10) {
                if let next {
                    Button {
                        if resting { skipRest() } else { toggle(next.exercise, next.index) }
                    } label: {
                        Label(resting ? "Passer le repos" : "Valider la série",
                              systemImage: resting ? "forward.end.fill" : "checkmark")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .contentTransition(.opacity)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    trashButton
                    if doneSets > 0 {
                        Button { finish() } label: {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .frame(width: 30, height: 48)
                        }
                        .buttonStyle(.glass)
                        .controlSize(.large)
                        .accessibilityLabel("Terminer et enregistrer la séance")
                        .transition(.scale.combined(with: .opacity))
                    }
                } else {
                    trashButton
                    Button { finish() } label: {
                        Label("Terminer la séance", systemImage: "checkmark")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
            }
            // Le bouton stop arrive à côté de la corbeille dès la première série validée.
            .animation(Motion.snappy, value: doneSets > 0)
            .padding(.top, 4)
            .animation(Motion.standard, value: resting)
        }
        .animation(Motion.standard, value: undo)
        .task(id: undo?.token) {
            guard undo != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { withAnimation(Motion.standard) { undo = nil } }
        }
        .sensoryFeedback(Haptic.action, trigger: loadNudges)
        // Série validée depuis ce bouton (la fiche de l'exercice a déjà sa propre vibration).
        .sensoryFeedback(trigger: doneSets) { old, new in opened == nil && new > old ? Haptic.action : nil }
        .reveal(3)
    }

    /// Une barre par exercice (ou superset), toutes de la même largeur,
    /// qui se remplit à chaque série validée.
    private var blocksBar: some View {
        let all = blocks
        let counts = all.map { b in b.members.reduce(0) { $0 + $1.sets.count } }
        return GeometryReader { geo in
            let gap: CGFloat = 5
            let usable = max(0, geo.size.width - gap * CGFloat(max(0, all.count - 1)))
            HStack(spacing: gap) {
                ForEach(Array(all.enumerated()), id: \.element.id) { i, b in
                    let doneInBlock = b.members.reduce(0) { $0 + (done[$1.persistentModelID]?.count ?? 0) }
                    let filled = counts[i] > 0 ? min(1, Double(doneInBlock) / Double(counts[i])) : 0
                    let width = usable / CGFloat(max(1, all.count))
                    Capsule()
                        .fill(.white.opacity(0.22))
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(.white)
                                .frame(width: width * CGFloat(filled))
                        }
                        .frame(width: width)
                }
            }
            .animation(Motion.gentle, value: doneSets)
        }
        .frame(height: 6)
    }
}

/// Fiches d'exercices côte à côte : on glisse à gauche ou à droite pour passer de l'une à l'autre.
/// En bas, un point par exercice le montre.
struct ExercisePager<Page: View>: View {
    let count: Int
    @State var page: Int
    /// Nom de chaque exercice (ou superset).
    var names: [String] = []
    /// Couleurs de la carte : le fond continue sous la barre du bas.
    var colors: [Color] = Theme.aurora
    @ViewBuilder let content: (_ index: Int, _ goTo: @escaping (Int) -> Void) -> Page
    @Environment(\.dismiss) private var dismiss
    /// Petit va-et-vient de la page à l'ouverture, pour montrer qu'on peut glisser.
    @State private var nudge: CGFloat = 0

    var body: some View {
        TabView(selection: $page) {
            ForEach(0..<count, id: \.self) { i in
                content(i) { target in go(target) }
                    .tag(i)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .offset(x: nudge)
        .background(AuroraBackground(colors: colors))
        .safeAreaInset(edge: .bottom) {
            if count > 1 { pagerBar }
        }
        .sensoryFeedback(Haptic.change, trigger: page)
        .task {
            // Une seule fois par ouverture : la fiche glisse un peu vers la gauche puis revient.
            guard count > 1, page < count - 1 else { return }
            try? await Task.sleep(for: .milliseconds(650))
            withAnimation(.easeInOut(duration: 0.28)) { nudge = -26 }
            try? await Task.sleep(for: .milliseconds(300))
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { nudge = 0 }
        }
    }

    private func go(_ target: Int) {
        if target >= 0 && target < count {
            withAnimation(Motion.standard) { page = target }
        } else {
            dismiss()
        }
    }

    /// Un point par exercice : celui en cours est plus long.
    private var pagerBar: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(.white.opacity(i == page ? 1 : 0.35))
                    .frame(width: i == page ? 18 : 6, height: 6)
            }
        }
        .animation(Motion.standard, value: page)
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Exercice \(page + 1) sur \(count)")
        .accessibilityHint("Glisse à gauche ou à droite pour changer d’exercice")
    }
}


// MARK: - Récompenses pendant la séance

/// Éclat de lumière qui traverse le fond à chaque série validée (une demi-seconde).
struct SetFlash: View {
    let trigger: Int
    let color: Color
    @State private var progress: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { g in
            RadialGradient(colors: [.white.opacity(0.55), color.opacity(0.45), .clear],
                           center: .bottom, startRadius: 0, endRadius: g.size.height * (0.35 + 0.65 * progress))
                .opacity(Double(1 - progress))
                .blendMode(.plusLighter)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onChange(of: trigger) { old, new in
            guard new > old, !reduceMotion else { return }
            progress = 0
            withAnimation(.easeOut(duration: 0.6)) { progress = 1 }
        }
    }
}

/// Record battu pendant la séance.
struct RecordMoment: Equatable {
    let exercise: String
    let kg: Double
    let reps: Int
}

/// Moment doré plein écran : « Nouveau record », l'exercice et la charge. Disparaît seul.
struct RecordMomentView: View {
    let moment: RecordMoment
    let dismiss: () -> Void
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            RadialGradient(colors: [Theme.sun.opacity(0.95), Color(hex: "FF7A00").opacity(0.75), .black.opacity(0.85)],
                           center: .center, startRadius: 20, endRadius: shown ? 520 : 180)
                .ignoresSafeArea()
            VStack(spacing: 10) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 64, weight: .semibold))
                    .symbolEffect(.bounce, value: shown)
                    .shadow(color: .black.opacity(0.3), radius: 10)
                Text("Nouveau record")
                    .font(Typo.display(Typo.large))
                    .tracking(Typo.displayTracking(Typo.large))
                    .multilineTextAlignment(.center)
                Text(moment.exercise)
                    .font(.system(size: 20, weight: .semibold))
                    .multilineTextAlignment(.center)
                Text("\(Fmt.weight(moment.kg)) kg × \(moment.reps)")
                    .font(Typo.metric(44))
                    .monospacedDigit()
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
            .padding(32)
            .scaleEffect(shown ? 1 : 0.85)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: dismiss)
        .sensoryFeedback(Haptic.reward, trigger: shown)
        .task {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) { shown = true }
            try? await Task.sleep(for: .seconds(2.4))
            dismiss()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Temps de la séance, dans la barre du haut : même ligne, même hauteur et même verre que le ✕.
struct LiveClock: View {
    let start: Date
    let color: Color

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let elapsed = max(0, Int(ctx.date.timeIntervalSince(start)))
            HStack(spacing: 8) {
                Circle().fill(color).frame(width: 7, height: 7)
                    .shadow(color: color, radius: 4)
                    .phaseAnimator([false, true]) { dot, on in dot.opacity(on ? 1 : 0.35) }
                Text(Fmt.clock(elapsed))
                    .font(.system(size: 16, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy, value: elapsed)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Temps de la séance \(Fmt.clock(elapsed))")
        }
    }
}

/// Grand titre en Futura Bold à l'interligne resserré : SwiftUI ne sait pas réduire l'interligne
/// sous celui de la police, on passe donc par un UILabel.
struct DisplayTitle: UIViewRepresentable {
    let text: String
    let size: CGFloat
    var maxLines: Int
    /// Hauteur de ligne en fraction de la taille du texte (Futura seule ≈ 1,3).
    var lineHeight: CGFloat

    init(_ text: String, size: CGFloat, maxLines: Int = 3, lineHeight: CGFloat = 1.02) {
        self.text = text
        self.size = size
        self.maxLines = maxLines
        self.lineHeight = lineHeight
    }

    func makeUIView(context: Context) -> TightLabel {
        let label = TightLabel()
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.accessibilityTraits = .header
        return label
    }

    func updateUIView(_ label: TightLabel, context: Context) {
        // L'écran de séance se redessine chaque seconde : on ne refait le texte que s'il a changé.
        let key = "\(text)|\(size)|\(maxLines)|\(lineHeight)"
        guard label.renderedKey != key else { return }
        label.renderedKey = key
        let font = Typo.displayUIFont(size)
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = size * lineHeight
        style.maximumLineHeight = size * lineHeight
        style.lineBreakMode = .byWordWrapping
        label.numberOfLines = maxLines
        // Les lignes resserrées font dépasser le haut des lettres (et les accents) : on leur laisse la place.
        label.topInset = ceil(size * 0.2)
        label.attributedText = NSAttributedString(string: text, attributes: [
            .font: font,
            .kern: Typo.displayTracking(size),
            .paragraphStyle: style,
            .foregroundColor: UIColor.white,
        ])
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: TightLabel, context: Context) -> CGSize? {
        let width = proposal.width ?? 320
        let fit = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: ceil(fit.height))
    }
}

final class TightLabel: UILabel {
    var topInset: CGFloat = 0
    /// Contenu déjà affiché (évite de refaire la mise en page à l'identique).
    var renderedKey: String?

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: UIEdgeInsets(top: topInset, left: 0, bottom: 0, right: 0)))
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let fit = super.sizeThatFits(size)
        return CGSize(width: fit.width, height: fit.height + topInset)
    }
}


/// Photos d'exercices décodées une seule fois (l'écran de séance se redessine chaque seconde).
enum PhotoCache {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(for exercise: Exercise) -> UIImage? {
        guard let data = exercise.photo else { return nil }
        let key = "\(exercise.persistentModelID.hashValue)-\(data.count)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}


/// Mémoire des conseils de charge pendant une séance (objet simple : le remplir ne redessine rien).
final class HintCache {
    var values: [String: (value: (text: String, delta: Double)?, at: Date)] = [:]
}


/// Passage de la carte à l'écran de séance : la carte monte en s'effaçant dans un flou,
/// l'écran de séance arrive du bas, net.
private struct StartLift: ViewModifier {
    var offset: CGFloat = 0
    var blur: CGFloat = 0
    var scale: CGFloat = 1
    var opacity: Double = 1

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale, anchor: .top)
            .offset(y: offset)
            .blur(radius: blur)
            .opacity(opacity)
    }
}
