import SwiftUI
import SwiftData
import Charts

// MARK: - Calculs

/// Une séance passée pour un exercice : les séries validées ce jour-là.
struct ExerciseSession: Identifiable {
    let date: Date
    /// Séries validées, dans l'ordre.
    let sets: [SetLog]
    /// Séries prévues ce jour-là.
    let planned: Int

    var id: Date { date }
    /// Meilleure série (1RM estimé le plus haut).
    var top: SetLog? { sets.max { Progression.e1RM($0) < Progression.e1RM($1) } }
    var best: Double { sets.map { Progression.e1RM($0) }.max() ?? 0 }
    var heaviest: Double { sets.map(\.kg).max() ?? 0 }
    var complete: Bool { planned > 0 && sets.count >= planned }
    var isBodyweight: Bool { heaviest <= 0 }

    /// « 80 kg × 8, 8, 7 » (ou « 12, 12, 10 rép. » sans charge).
    var summary: String {
        let reps = sets.map { "\($0.reps)" }.joined(separator: ", ")
        if isBodyweight { return reps + " rép." }
        let weights = Set(sets.map(\.kg))
        if weights.count == 1 { return "\(Fmt.weight(heaviest)) kg × " + reps }
        return sets.map { "\(Fmt.weight($0.kg))×\($0.reps)" }.joined(separator: ", ")
    }
}

struct LoadSuggestion {
    let symbol: String
    let text: String
    /// Kilos à ajouter à chaque série chargée (0 = rien à appliquer).
    let delta: Double
}

enum Progression {
    /// Clé de regroupement : même exercice malgré les majuscules ou les accents.
    static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Theme.fr)
    }

    /// 1RM estimé (formule d'Epley). Sans charge, on compare simplement les répétitions.
    static func e1RM(kg: Double, reps: Int) -> Double {
        if kg <= 0 { return Double(reps) }
        let r = Double(min(max(reps, 1), 15))
        return r <= 1 ? kg : kg * (1 + r / 30)
    }

    static func e1RM(_ set: SetLog) -> Double { e1RM(kg: set.kg, reps: set.reps) }

    /// Séances passées d'un exercice, de la plus récente à la plus ancienne.
    static func sessions(for name: String, in logs: [SetLog]) -> [ExerciseSession] {
        let k = key(name)
        let mine = logs.filter { key($0.exercise) == k }
        return Dictionary(grouping: mine, by: \.date)
            .map { date, sets in
                ExerciseSession(date: date,
                                sets: sets.sorted { $0.setIndex < $1.setIndex },
                                planned: sets.map(\.setsPlanned).max() ?? sets.count)
            }
            .sorted { $0.date > $1.date }
    }

    /// Meilleur 1RM estimé jamais validé (nil si l'exercice n'a pas d'historique).
    static func bestEver(for name: String, in logs: [SetLog]) -> Double? {
        let k = key(name)
        return logs.filter { key($0.exercise) == k }.map { e1RM($0) }.max()
    }

    /// Palier de charge selon le poids : petits haltères au kilo, barres de 2,5 en 2,5.
    static func step(for kg: Double) -> Double {
        kg < 10 ? 1 : (kg < 40 ? 2 : 2.5)
    }

    /// Charge proposée pour la séance du jour, d'après la dernière fois.
    static func suggestion(last: ExerciseSession?, plannedKg: Double) -> LoadSuggestion? {
        guard let last else { return nil }
        if plannedKg > last.heaviest && last.heaviest > 0 {
            return LoadSuggestion(symbol: "arrow.up.right",
                                  text: "Nouveau palier prévu : \(Fmt.weight(plannedKg)) kg",
                                  delta: 0)
        }
        guard last.complete else {
            return LoadSuggestion(symbol: "equal",
                                  text: "\(last.sets.count)/\(last.planned) séries la dernière fois : garde la même charge et valide-les toutes",
                                  delta: 0)
        }
        if last.isBodyweight {
            return LoadSuggestion(symbol: "plus", text: "Toutes les séries validées : une répétition de plus par série", delta: 0)
        }
        let base = max(plannedKg, last.heaviest)
        let target = base + step(for: base)
        return LoadSuggestion(symbol: "arrow.up",
                              text: "Toutes les séries validées : passe à \(Fmt.weight(target)) kg",
                              delta: target - plannedKg)
    }
}

// MARK: - Stagnation

extension Progression {
    private static let handledKey = "plateauHandled"

    /// Date à laquelle on a choisi une solution pour cet exercice : la stagnation n'est recomptée qu'après.
    static func plateauHandled(_ name: String) -> Date? {
        let all = UserDefaults.standard.dictionary(forKey: handledKey) as? [String: Double] ?? [:]
        return all[key(name)].map { Date(timeIntervalSince1970: $0) }
    }

    static func markPlateauHandled(_ name: String) {
        var all = UserDefaults.standard.dictionary(forKey: handledKey) as? [String: Double] ?? [:]
        all[key(name)] = Date.now.timeIntervalSince1970
        UserDefaults.standard.set(all, forKey: handledKey)
    }

    /// Nombre de séances d'affilée sans battre son meilleur niveau (1RM estimé), 3 au minimum ; nil sinon.
    /// `sessions` va de la plus récente à la plus ancienne.
    static func plateau(_ sessions: [ExerciseSession], name: String) -> Int? {
        let handled = plateauHandled(name)
        var count = 0
        for (i, s) in sessions.enumerated() {
            if let handled, s.date <= handled { break }
            let older = sessions.dropFirst(i + 1).map(\.best).max()
            guard let older, s.best <= older + 0.01 else { break }
            count += 1
        }
        return count >= 3 ? count : nil
    }

    /// Bornes de répétitions d'une série prévue : « 6–8 » → (6, 8), « 10 » → (10, 10).
    static func repRange(_ text: String) -> (low: Int, high: Int)? {
        let parts = text.components(separatedBy: CharacterSet(charactersIn: "-–—/à "))
            .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard let low = parts.first else { return nil }
        return (low, parts.count > 1 ? parts[1] : low)
    }

    /// Arrondi au palier de charge (2,5 kg pour une barre, 1 ou 2 kg pour les haltères légers).
    static func rounded(_ kg: Double) -> Double {
        let s = step(for: kg)
        return max(0, (kg / s).rounded() * s)
    }
}

// MARK: - Carte « dernière fois » dans la fiche exercice

struct ExerciseHistoryCard: View {
    let exercise: Exercise
    let palette: CardPalette
    var isCardio: Bool = false
    @Environment(\.modelContext) private var context
    @Query(sort: \SetLog.date, order: .reverse) private var setLogs: [SetLog]
    @State private var showProgress = false
    @State private var applied = 0
    /// Change après avoir choisi une solution à la stagnation : le bloc disparaît.
    @State private var plateauAnswered = 0
    @State private var showVariantTip = false

    var body: some View {
        let sessions = Progression.sessions(for: exercise.name, in: setLogs)
        let last = sessions.first
        let planned = exercise.sets.map(\.kg).max() ?? 0
        let record = sessions.compactMap(\.top).max { Progression.e1RM($0) < Progression.e1RM($1) }
        // Stagnation : 3 séances ou plus sans progrès (exercices avec charge uniquement).
        let stalled: Int? = {
            _ = plateauAnswered
            guard !isCardio, let last, !last.isBodyweight else { return nil }
            return Progression.plateau(sessions, name: exercise.name)
        }()
        // Quand l'exercice stagne, ajouter du poids n'est plus la bonne réponse : on propose autre chose.
        let suggestion = isCardio || stalled != nil ? nil : Progression.suggestion(last: last, plannedKg: planned)

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(last.map { "Dernière fois · " + $0.date.formatted(.dateTime.day().month(.abbreviated).locale(Theme.fr)) }
                         ?? "Première fois")
                        .font(Typo.label)
                        .foregroundStyle(Theme.secondary)
                    Text(last?.summary ?? "Les séries que tu valides aujourd’hui serviront de référence.")
                        .font(.system(size: last == nil ? 15 : 19, weight: last == nil ? .regular : .medium))
                        .monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if sessions.count >= 2 {
                    Button { showProgress = true } label: {
                        Sparkline(values: sessions.prefix(10).reversed().map(\.best), color: palette.b)
                            .frame(width: 84, height: 34)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Voir la progression")
                }
            }

            if let record, !isCardio {
                HStack(spacing: 8) {
                    Image(systemName: "trophy.fill")
                        .foregroundStyle(Theme.sun)
                    Text(record.kg > 0
                         ? "Record : \(Fmt.weight(record.kg)) kg × \(record.reps) · 1RM ≈ \(Fmt.weight(Progression.e1RM(record).rounded())) kg"
                         : "Record : \(record.reps) répétitions")
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .font(.system(size: 14, weight: .medium))
            }

            if let suggestion {
                HStack(spacing: 10) {
                    Image(systemName: suggestion.symbol)
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(.white.opacity(0.14)))
                    Text(suggestion.text)
                        .font(.system(size: 14, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    if suggestion.delta > 0 {
                        Button("Appliquer") { apply(suggestion.delta) }
                            .font(.system(size: 13, weight: .semibold))
                            .buttonStyle(.glass)
                            .controlSize(.small)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .animation(Motion.standard, value: suggestion.delta)
            }

            if let stalled {
                plateauPanel(stalled)
            }

            if sessions.count >= 2 {
                Button { showProgress = true } label: {
                    HStack(spacing: 6) {
                        Text("Voir la progression")
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(radius: Theme.panelRadius, tint: palette.a)
        .sensoryFeedback(Haptic.action, trigger: applied)
        .sheet(isPresented: $showProgress) {
            ExerciseProgressView(name: exercise.name, palette: palette)
        }
    }

    // MARK: Stagnation

    private func plateauPanel(_ count: Int) -> some View {
        let reps = exercise.sortedSets.first.flatMap { Progression.repRange($0.reps) }
        // Séries plutôt longues : on passe en force (moins de répétitions, plus lourd), et inversement.
        let goHeavy = (reps?.low ?? 8) >= 8
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "pause.circle.fill")
                    .foregroundStyle(Theme.sun)
                Text("Pas de progrès depuis \(count) séances")
                    .font(.system(size: 15, weight: .semibold))
            }
            Text("Ton corps s’est habitué. Choisis une option pour relancer la progression :")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            plateauOption("Semaine légère", detail: "−10 % sur toutes les séries, puis on repart plus fort", symbol: "arrow.down.right") {
                updateSets(kgFactor: 0.9, reps: nil)
            }
            plateauOption(goHeavy ? "Plage de force" : "Plage de volume",
                          detail: goHeavy ? "5 à 6 répétitions, +7,5 % de charge" : "10 à 12 répétitions, −10 % de charge",
                          symbol: "arrow.left.arrow.right") {
                updateSets(kgFactor: goHeavy ? 1.075 : 0.9, reps: goHeavy ? "5–6" : "10–12")
            }
            plateauOption("Changer de variante",
                          detail: showVariantTip
                            ? "Pendant 3 à 4 semaines : haltères au lieu de barre, autre inclinaison ou autre prise. Modifie l’exercice avec le bouton « Modifier »."
                            : "Un angle différent pour débloquer",
                          symbol: "shuffle") {
                if showVariantTip {
                    Progression.markPlateauHandled(exercise.name)
                    withAnimation(Motion.standard) { plateauAnswered += 1 }
                } else {
                    withAnimation(Motion.standard) { showVariantTip = true }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous).fill(.white.opacity(0.08)))
        .transition(.blurReplace)
    }

    private func plateauOption(_ title: String, detail: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(.white.opacity(0.14)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                    Text(detail)
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .opacity(0.5)
            }
            .foregroundStyle(.white)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Applique une solution à la stagnation : charge (arrondie au palier) et, si besoin, répétitions.
    private func updateSets(kgFactor: Double, reps: String?) {
        withAnimation(Motion.standard) {
            for set in exercise.sets {
                if set.kg > 0 { set.kg = Progression.rounded(set.kg * kgFactor) }
                if let reps { set.reps = reps }
            }
        }
        try? context.save()
        Progression.markPlateauHandled(exercise.name)
        applied += 1
        withAnimation(Motion.standard) { plateauAnswered += 1 }
    }

    /// Ajoute la charge proposée à chaque série chargée du programme.
    private func apply(_ delta: Double) {
        withAnimation(Motion.standard) {
            for set in exercise.sets where set.kg > 0 {
                set.kg = ((set.kg + delta) * 4).rounded() / 4
            }
        }
        try? context.save()
        applied += 1
    }
}

/// Mini-courbe sans axes.
struct Sparkline: View {
    let values: [Double]
    var color: Color = .white

    var body: some View {
        let lo = (values.min() ?? 0) * 0.96
        let hi = max((values.max() ?? 1) * 1.02, lo + 1)
        Chart(Array(values.enumerated()), id: \.offset) { item in
            LineMark(x: .value("i", item.offset), y: .value("v", item.element))
                .interpolationMethod(.catmullRom)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                .foregroundStyle(LinearGradient(colors: [color.opacity(0.6), .white], startPoint: .leading, endPoint: .trailing))
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: lo...hi)
    }
}

// MARK: - Courbe de progression d'un exercice

struct ExerciseProgressView: View {
    let name: String
    let palette: CardPalette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \SetLog.date, order: .reverse) private var setLogs: [SetLog]
    @State private var selected: Date?
    @State private var drawn = false
    @State private var period: ChartPeriod = .day

    /// Meilleure séance de chaque période (jour, semaine, mois ou année).
    struct ProgressPoint: Identifiable {
        let date: Date
        let session: ExerciseSession
        var best: Double { session.best }
        var id: Date { date }
    }

    var body: some View {
        let sessions = Progression.sessions(for: name, in: setLogs)
        let chrono = Array(sessions.reversed())
        let points = Self.points(chrono, period: period)
        let bodyweight = sessions.allSatisfy(\.isBodyweight)
        let record = sessions.map(\.best).max() ?? 0
        let focus = selectedPoint(in: points) ?? points.last
        let first = chrono.first?.best ?? 0
        let lo = (sessions.map(\.best).min() ?? 0) * 0.92
        let hi = max(record * 1.05, lo + 1)
        let unit = bodyweight ? "rép." : "kg"

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(focus.map { period.label($0.date) + (period == .day ? "" : " · meilleure séance") } ?? "")
                            .font(Typo.label)
                            .foregroundStyle(Theme.secondary)
                        let shown = drawn ? Int((focus?.best ?? 0).rounded()) : 0
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(shown)")
                                .font(Typo.metric(72))
                                .tracking(Typo.displayTracking(72))
                                .monospacedDigit()
                                .contentTransition(.numericText(value: Double(shown)))
                            Text(bodyweight ? "rép." : "kg · 1RM estimé")
                                .font(Typo.metric(18))
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        if let focus {
                            Text(focus.session.summary)
                                .font(.system(size: 15, weight: .medium))
                                .monospacedDigit()
                        }
                    }
                    .animation(Motion.snappy, value: focus?.date)
                    .sensoryFeedback(Haptic.change, trigger: focus?.date)

                    if chrono.count >= 2 {
                        PeriodPicker(period: $period)
                    }

                    if points.count >= 2 {
                        Chart {
                            ForEach(points) { s in
                                AreaMark(x: .value("Date", s.date),
                                         yStart: .value("Bas", lo),
                                         yEnd: .value("Valeur", s.best))
                                    .interpolationMethod(.catmullRom)
                                    .foregroundStyle(LinearGradient(colors: [palette.a.opacity(0.55), .clear],
                                                                    startPoint: .top, endPoint: .bottom))
                                LineMark(x: .value("Date", s.date), y: .value("Valeur", s.best))
                                    .interpolationMethod(.catmullRom)
                                    .lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                                    .foregroundStyle(LinearGradient(colors: [palette.c, palette.b, .white],
                                                                    startPoint: .leading, endPoint: .trailing))
                            }
                            RuleMark(y: .value("Record", record))
                                .foregroundStyle(Theme.sun.opacity(0.7))
                                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                                .annotation(position: .top, alignment: .leading) {
                                    Text("Record").font(Typo.label).foregroundStyle(Theme.sun)
                                }
                            if let focus {
                                PointMark(x: .value("Date", focus.date), y: .value("Valeur", focus.best))
                                    .foregroundStyle(.white)
                                    .symbolSize(70)
                            }
                        }
                        .chartYScale(domain: lo...hi)
                        .chartYAxis {
                            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 5])).foregroundStyle(.white.opacity(0.15))
                                AxisValueLabel().foregroundStyle(.white.opacity(0.4))
                            }
                        }
                        .chartXAxis {
                            AxisMarks(values: ChartPeriod.axisDates(points.map(\.date))) { _ in
                                AxisValueLabel(format: period.axisFormat)
                                    .foregroundStyle(.white.opacity(0.45))
                            }
                        }
                        .chartXSelection(value: $selected)
                        .frame(height: 200)
                        .mask(alignment: .leading) {
                            GeometryReader { g in
                                Rectangle().frame(width: g.size.width * (drawn ? 1 : 0))
                            }
                        }
                    } else {
                        Text(chrono.count < 2 ? "Encore une séance et ta courbe apparaît ici."
                                              : "Pas encore assez de séances pour une courbe par \(period.rawValue.lowercased()).")
                            .font(Typo.body)
                            .foregroundStyle(Theme.secondary)
                            .padding(.vertical, 30)
                    }

                    HStack(spacing: 10) {
                        StatTile(label: "Record", value: "\(Int(record.rounded()))", unit: unit, tint: palette.a)
                        StatTile(label: "Depuis le début",
                                 value: first > 0 ? ((record >= first ? "+" : "−") + "\(Int(abs(record / first - 1) * 100))") : "—",
                                 unit: first > 0 ? "%" : "", tint: palette.a)
                        StatTile(label: "Séances", value: "\(sessions.count)", tint: palette.a)
                    }
                    .fixedSize(horizontal: false, vertical: true)

                    SectionHeader("Historique")
                    VStack(spacing: 0) {
                        ForEach(sessions.prefix(30)) { s in
                            HStack {
                                Text(s.date.formatted(.dateTime.day().month(.abbreviated).year(.twoDigits).locale(Theme.fr)))
                                    .font(Typo.label)
                                    .foregroundStyle(Theme.secondary)
                                    .frame(width: 82, alignment: .leading)
                                Text(s.summary)
                                    .font(.system(size: 15))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                Spacer()
                                if s.best >= record && record > 0 {
                                    Image(systemName: "trophy.fill").foregroundStyle(Theme.sun)
                                }
                            }
                            .frame(height: 44)
                            if s.id != sessions.prefix(30).last?.id {
                                Divider().overlay(.white.opacity(0.12))
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .glassPanel()
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .background(AuroraBackground(colors: palette.aurora))
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
            .onAppear {
                if reduceMotion { drawn = true } else {
                    withAnimation(.easeOut(duration: 1.0).delay(0.2)) { drawn = true }
                }
            }
        }
    }

    private func selectedPoint(in points: [ProgressPoint]) -> ProgressPoint? {
        guard let selected else { return nil }
        return points.min { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }
    }

    static func points(_ chrono: [ExerciseSession], period: ChartPeriod) -> [ProgressPoint] {
        let buckets = Set(period.buckets(since: chrono.first?.date))
        let groups = Dictionary(grouping: chrono) { period.start(of: $0.date) }
        return groups.compactMap { b, ss in
            guard buckets.contains(b), let top = ss.max(by: { $0.best < $1.best }) else { return nil }
            return ProgressPoint(date: b, session: top)
        }
        .sorted { $0.date < $1.date }
    }
}
