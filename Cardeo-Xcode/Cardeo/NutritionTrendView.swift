import SwiftUI
import SwiftData
import Charts

struct WeightPoint: Identifiable {
    let date: Date
    let kg: Double
    var id: Date { date }
}

struct KcalPoint: Identifiable {
    let date: Date
    let kcal: Int
    let protein: Int
    var id: Date { date }
}

/// Poids (courbe, tendance, pesées) ou nutrition (calories et protéines), selon `focus`.
struct NutritionTrendView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \MealLog.date, order: .reverse) private var mealLogs: [MealLog]
    @Query(sort: \WeightLog.date) private var weightLogs: [WeightLog]
    @AppStorage("goalKcal") private var goalKcal = 2600
    @AppStorage("goalProtein") private var goalProtein = 160
    @AppStorage("goalWeight") private var goalWeight: Double = 0
    @State private var addingWeight = false
    @State private var drawn = false
    @State private var period: ChartPeriod = .day
    @State private var coachAnswered = 0

    /// Deux pages distinctes : le poids (depuis le profil), la nutrition (depuis le Food Deck).
    enum Focus { case weight, nutrition }
    var focus: Focus = .nutrition

    /// Les 25 derniers repas, regroupés par jour (« Aujourd'hui », « Hier », « Lundi 30 novembre »).
    private var mealHistory: some View {
        let cal = Calendar.current
        let recent = Array(mealLogs.sorted { $0.date > $1.date }.prefix(25))
        let days = Dictionary(grouping: recent) { cal.startOfDay(for: $0.date) }
            .sorted { $0.key > $1.key }
        return VStack(alignment: .leading, spacing: 14) {
            ForEach(days, id: \.key) { day, logs in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(Self.dayTitle(day))
                            .font(Typo.label)
                            .foregroundStyle(Theme.secondary)
                        Spacer()
                        Text("\(logs.reduce(0) { $0 + $1.kcal }) kcal · \(logs.reduce(0) { $0 + $1.protein }) g")
                            .font(Typo.label)
                            .monospacedDigit()
                            .foregroundStyle(Theme.secondary)
                    }
                    VStack(spacing: 0) {
                        ForEach(logs) { log in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(log.name)
                                        .font(.system(size: 16, weight: .semibold))
                                        .lineLimit(1)
                                    Text(log.date.formatted(.dateTime.hour().minute().locale(Theme.fr)))
                                        .font(.system(size: 13))
                                        .foregroundStyle(Theme.secondary)
                                }
                                Spacer(minLength: 8)
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("\(log.kcal) kcal")
                                        .font(Typo.metric(16))
                                        .monospacedDigit()
                                    Text("\(log.protein) g prot.")
                                        .font(.system(size: 13))
                                        .foregroundStyle(Theme.secondary)
                                }
                            }
                            .padding(.vertical, 10)
                            if log.id != logs.last?.id { Divider().overlay(.white.opacity(0.08)) }
                        }
                    }
                    .padding(.horizontal, 16)
                    .glassPanel()
                }
            }
        }
        .foregroundStyle(.white)
    }

    private static func dayTitle(_ day: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return "AUJOURD’HUI" }
        if cal.isDateInYesterday(day) { return "HIER" }
        return Fmt.dayLong(day).uppercased(with: Theme.fr)
    }

    var body: some View {
        let weights = Self.mergedWeights(manual: weightLogs, health: Health.shared.snapshot?.weights ?? [], days: 5 * 366)
        let days = Self.dailyIntake(mealLogs, days: 14)
        // Graphiques : un point par jour, par semaine, par mois ou par année.
        let weightSeries = Self.weightSeries(weights, period: period)
        let mealsSince = mealLogs.last?.date
        let kcalBuckets = period.buckets(since: mealsSince)
        let kcalSeries = Self.intakeSeries(mealLogs, period: period, buckets: kcalBuckets)
        let week = days.suffix(7).filter { $0.kcal > 0 }
        let avgKcal = week.isEmpty ? nil : week.map(\.kcal).reduce(0, +) / week.count
        let avgProtein = week.isEmpty ? nil : week.map(\.protein).reduce(0, +) / week.count
        let trend = Self.weeklyTrend(weights.filter { $0.date >= Calendar.current.date(byAdding: .day, value: -28, to: .now) ?? .now })
        let current = weights.last?.kg

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if focus == .weight {
                    LargeTitle(title: "Poids",
                               subtitle: current.map { "\(Fmt.weight($0)) kg" + (goalWeight > 0 ? " · objectif \(Fmt.weight(goalWeight)) kg" : "") }
                                    ?? "Ajoute une pesée pour suivre ta courbe")
                        .reveal(0)

                    if let insight = insight(current: current, trend: trend, avgKcal: avgKcal) {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: insight.symbol)
                                .font(.system(size: 18, weight: .semibold))
                                .frame(width: 36, height: 36)
                                .glassEffect(.regular, in: .circle)
                            Text(insight.text)
                                .font(.system(size: 15, weight: .medium))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(14)
                        .glassPanel(radius: Theme.panelRadius)
                        .reveal(1)
                    }

                    PeriodPicker(period: $period).reveal(2)
                    weightChart(weightSeries, hasAny: !weights.isEmpty).reveal(2)

                    HStack(spacing: 10) {
                        StatTile(label: "Actuel", value: current.map { Fmt.weight($0) } ?? "—", unit: current == nil ? "" : "kg")
                        StatTile(label: "Tendance", value: trend.map { ($0 >= 0 ? "+" : "−") + Fmt.weight(abs($0)) } ?? "—",
                                 unit: trend == nil ? "" : "kg/sem.")
                        StatTile(label: "Objectif", value: goalWeight > 0 ? Fmt.weight(goalWeight) : "—",
                                 unit: goalWeight > 0 ? "kg" : "")
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .reveal(3)

                    Button { addingWeight = true } label: {
                        Label("Ajouter une pesée", systemImage: "plus")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    .padding(.top, 6)
                    .reveal(4)
                } else {
                    LargeTitle(title: "Nutrition",
                               subtitle: avgKcal.map { "\($0) kcal par jour en moyenne cette semaine" }
                                    ?? "Note tes repas pour suivre tes apports")
                        .reveal(0)

                    // Objectif de calories qui suit la courbe de poids.
                    if coachAnswered >= 0,
                       let advice = CalorieCoach.advice(weights: weights, goalWeight: goalWeight, goalKcal: goalKcal) {
                        CalorieAdviceBanner(advice: advice) {
                            withAnimation(Motion.standard) { coachAnswered += 1 }
                        }
                        .transition(.blurReplace)
                        .reveal(1)
                    }

                    HStack(spacing: 10) {
                        StatTile(label: "Calories", value: avgKcal.map { "\($0)" } ?? "—", unit: avgKcal == nil ? "" : "/jour",
                                 note: "objectif \(goalKcal)")
                        StatTile(label: "Protéines", value: avgProtein.map { "\($0)" } ?? "—", unit: avgProtein == nil ? "" : "g/jour",
                                 note: "objectif \(goalProtein) g")
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .reveal(1)

                    PeriodPicker(period: $period).reveal(2)
                    SectionHeader(period == .day ? "Calories par jour" : "Calories · moyenne par jour").reveal(2)
                    kcalChart(kcalSeries).reveal(2)

                    // Historique : les derniers repas notés, regroupés par jour.
                    if !mealLogs.isEmpty {
                        SectionHeader("Derniers repas").padding(.top, 6).reveal(3)
                        mealHistory.reveal(3)
                    }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(AuroraBackground(colors: [Theme.ember, Theme.sun, Theme.magenta, Theme.violet]))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $addingWeight) {
            WeightEntrySheet(initial: current ?? 75)
                .presentationDetents([.height(300)])
        }
        .onAppear {
            if reduceMotion { drawn = true } else {
                withAnimation(.easeOut(duration: 1.0).delay(0.2)) { drawn = true }
            }
        }
        .task { await Health.shared.refresh() }
    }

    // MARK: Graphiques

    @ViewBuilder
    private func weightChart(_ points: [WeightPoint], hasAny: Bool) -> some View {
        if points.count < 2 {
            Text(!hasAny
                 ? "Aucune pesée pour l’instant. Ajoute-en une ici, ou connecte Apple Santé si tu as une balance connectée."
                 : (period == .day ? "Encore une pesée et ta courbe apparaît."
                                   : "Pas encore assez de pesées pour une courbe par \(period.rawValue.lowercased())."))
                .font(.system(size: 14))
                .foregroundStyle(Theme.secondary)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassPanel()
        } else {
            let values = points.map(\.kg) + (goalWeight > 0 ? [goalWeight] : [])
            let lo = (values.min() ?? 0) - 1
            let hi = (values.max() ?? 1) + 1
            Chart {
                ForEach(points) { p in
                    AreaMark(x: .value("Date", p.date), yStart: .value("Bas", lo), yEnd: .value("Poids", p.kg))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(LinearGradient(colors: [Theme.sun.opacity(0.4), .clear], startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Date", p.date), y: .value("Poids", p.kg))
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                        .foregroundStyle(LinearGradient(colors: [Theme.ember, Theme.sun, .white], startPoint: .leading, endPoint: .trailing))
                }
                if goalWeight > 0 {
                    RuleMark(y: .value("Objectif", goalWeight))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                        .annotation(position: .top, alignment: .leading) {
                            Text("Objectif").font(Typo.label).foregroundStyle(.white.opacity(0.7))
                        }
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
            .frame(height: 190)
            .mask(alignment: .leading) {
                GeometryReader { g in Rectangle().frame(width: g.size.width * (drawn ? 1 : 0)) }
            }
            .padding(16)
            .glassPanel()
        }
    }

    private func kcalChart(_ days: [KcalPoint]) -> some View {
        Chart {
            ForEach(days) { d in
                BarMark(x: .value("Date", d.date, unit: period.component), y: .value("kcal", drawn ? d.kcal : 0))
                    .cornerRadius(5)
                    .foregroundStyle(d.kcal > goalKcal
                                     ? AnyShapeStyle(LinearGradient(colors: [Theme.ember, Theme.magenta], startPoint: .top, endPoint: .bottom))
                                     : AnyShapeStyle(LinearGradient(colors: [Theme.sun, Theme.ember], startPoint: .top, endPoint: .bottom)))
            }
            RuleMark(y: .value("Objectif", goalKcal))
                .foregroundStyle(.white.opacity(0.55))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 5])).foregroundStyle(.white.opacity(0.15))
                AxisValueLabel().foregroundStyle(.white.opacity(0.4))
            }
        }
        .chartXAxis {
            AxisMarks(values: ChartPeriod.axisDates(days.map(\.date))) { _ in
                AxisValueLabel(format: period.axisFormat)
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
        .frame(height: 150)
        .padding(16)
        .glassPanel()
    }

    // MARK: Calculs

    private func insight(current: Double?, trend: Double?, avgKcal: Int?) -> (symbol: String, text: String)? {
        guard let current, let trend else { return nil }
        let pace = Fmt.weight(abs(trend)) + " kg par semaine"
        let food = avgKcal.map { " Ta moyenne : \($0) kcal par jour pour un objectif de \(goalKcal)." } ?? ""
        guard goalWeight > 0, abs(goalWeight - current) >= 0.5 else {
            if abs(trend) < 0.15 { return ("equal.circle", "Ton poids est stable." + food) }
            return (trend > 0 ? "arrow.up.right" : "arrow.down.right",
                    (trend > 0 ? "Ton poids monte de " : "Ton poids baisse de ") + pace + "." + food)
        }
        let wantsDown = goalWeight < current
        let movingRight = wantsDown ? trend <= -0.1 : trend >= 0.1
        if movingRight {
            let weeks = Int((abs(goalWeight - current) / max(0.1, abs(trend))).rounded())
            return ("checkmark.circle", "Sur la bonne voie : \(trend > 0 ? "+" : "−")\(pace). Objectif dans environ \(weeks) semaines à ce rythme." + food)
        }
        return (wantsDown ? "arrow.down.circle" : "arrow.up.circle",
                (wantsDown ? "Ton poids ne baisse pas encore." : "Ton poids ne monte pas encore.") + food)
    }

    /// Une pesée par jour (la dernière), Apple Santé et pesées à la main confondues.
    static func mergedWeights(manual: [WeightLog], health: [(date: Date, kg: Double)], days: Int) -> [WeightPoint] {
        let cal = Calendar.current
        let since = cal.date(byAdding: .day, value: -days, to: .now) ?? .now
        var byDay: [Date: (date: Date, kg: Double)] = [:]
        let all = manual.map { (date: $0.date, kg: $0.kg) } + health
        for w in all where w.date >= since {
            let d = cal.startOfDay(for: w.date)
            if let existing = byDay[d], existing.date > w.date { continue }
            byDay[d] = w
        }
        return byDay.map { WeightPoint(date: $0.key, kg: $0.value.kg) }.sorted { $0.date < $1.date }
    }

    /// Poids moyen par période (seules les périodes avec une pesée ont un point).
    static func weightSeries(_ weights: [WeightPoint], period: ChartPeriod) -> [WeightPoint] {
        let buckets = Set(period.buckets(since: weights.first?.date))
        let groups = Dictionary(grouping: weights) { period.start(of: $0.date) }
        return groups.compactMap { b, ws in
            buckets.contains(b) ? WeightPoint(date: b, kg: ws.map(\.kg).reduce(0, +) / Double(ws.count)) : nil
        }
        .sorted { $0.date < $1.date }
    }

    /// Apports par jour (vue Jour), ou moyenne par jour des journées renseignées de chaque période.
    static func intakeSeries(_ logs: [MealLog], period: ChartPeriod, buckets: [Date]) -> [KcalPoint] {
        let cal = Calendar.current
        let from = buckets.first ?? .now
        var byDay: [Date: (kcal: Int, protein: Int)] = [:]
        for l in logs where l.date >= from {
            let d = cal.startOfDay(for: l.date)
            let v = byDay[d] ?? (0, 0)
            byDay[d] = (v.kcal + l.kcal, v.protein + l.protein)
        }
        if period == .day {
            return buckets.map { KcalPoint(date: $0, kcal: byDay[$0]?.kcal ?? 0, protein: byDay[$0]?.protein ?? 0) }
        }
        let groups = Dictionary(grouping: byDay) { period.start(of: $0.key) }
        return buckets.map { b in
            let ds = groups[b] ?? []
            let n = max(1, ds.count)
            return KcalPoint(date: b, kcal: ds.reduce(0) { $0 + $1.value.kcal } / n,
                             protein: ds.reduce(0) { $0 + $1.value.protein } / n)
        }
    }

    static func dailyIntake(_ logs: [MealLog], days: Int) -> [KcalPoint] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        return (0..<days).reversed().compactMap { offset in
            guard let d = cal.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let dayLogs = logs.filter { cal.isDate($0.date, inSameDayAs: d) }
            return KcalPoint(date: d, kcal: dayLogs.reduce(0) { $0 + $1.kcal }, protein: dayLogs.reduce(0) { $0 + $1.protein })
        }
    }

    /// Pente de la droite de tendance, en kg par semaine (nil avec moins de 2 pesées sur 4 jours).
    static func weeklyTrend(_ points: [WeightPoint]) -> Double? {
        guard points.count >= 2, let first = points.first?.date, let last = points.last?.date,
              last.timeIntervalSince(first) >= 4 * 86_400 else { return nil }
        let xs = points.map { $0.date.timeIntervalSince(first) / 86_400 }
        let ys = points.map(\.kg)
        let n = Double(points.count)
        let mx = xs.reduce(0, +) / n
        let my = ys.reduce(0, +) / n
        var num = 0.0, den = 0.0
        for (x, y) in zip(xs, ys) {
            num += (x - mx) * (y - my)
            den += (x - mx) * (x - mx)
        }
        guard den > 0 else { return nil }
        return num / den * 7
    }
}

/// Saisie rapide d'une pesée.
struct WeightEntrySheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var kg: Double
    @State private var saved = 0

    init(initial: Double) {
        _kg = State(initialValue: (initial * 10).rounded() / 10)
    }

    var body: some View {
        VStack(spacing: 18) {
            Text("Nouvelle pesée")
                .font(Typo.section)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Fmt.weight(kg))
                    .font(Typo.metric(64))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: kg))
                Text("kg").font(Typo.metric(20)).foregroundStyle(Theme.secondary)
            }
            HStack(spacing: 12) {
                stepButton("minus", -0.1)
                stepButton("plus", 0.1)
            }
            Button {
                context.insert(WeightLog(date: .now, kg: kg))
                try? context.save()
                saved += 1
                dismiss()
            } label: {
                Text("Enregistrer")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
        }
        .padding(24)
        .sensoryFeedback(Haptic.action, trigger: saved)
    }

    private func stepButton(_ symbol: String, _ delta: Double) -> some View {
        Button {
            withAnimation(Motion.snappy) { kg = max(20, ((kg + delta) * 10).rounded() / 10) }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .frame(width: 64, height: 48)
        }
        .buttonStyle(.glass)
        .buttonRepeatBehavior(.enabled)
        .sensoryFeedback(Haptic.change, trigger: kg)
    }
}
