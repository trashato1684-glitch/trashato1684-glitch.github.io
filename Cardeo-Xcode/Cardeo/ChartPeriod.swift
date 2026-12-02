import SwiftUI

/// Échelle de temps commune à tous les graphiques : un point par jour, par semaine, par mois ou par année.
enum ChartPeriod: String, CaseIterable, Identifiable {
    case day = "Jour"
    case week = "Semaine"
    case month = "Mois"
    case year = "Année"

    var id: String { rawValue }

    /// Calendrier de l'appli : semaines du lundi au dimanche.
    static var calendar: Calendar { Week.calendar }

    var component: Calendar.Component {
        switch self {
        case .day: return .day
        case .week: return .weekOfYear
        case .month: return .month
        case .year: return .year
        }
    }

    /// Nombre de points affichés au plus : 30 jours, 12 semaines, 12 mois, 5 ans.
    var count: Int {
        switch self {
        case .day: return 30
        case .week: return 12
        case .month: return 12
        case .year: return 5
        }
    }

    /// Début de la période qui contient `date`.
    func start(of date: Date) -> Date {
        Self.calendar.dateInterval(of: component, for: date)?.start ?? Self.calendar.startOfDay(for: date)
    }

    /// Début de la période suivante.
    func end(of bucket: Date) -> Date {
        Self.calendar.date(byAdding: component, value: 1, to: bucket) ?? bucket
    }

    /// Débuts des dernières périodes, de la plus ancienne à l'actuelle.
    /// Les périodes d'avant les premières données (`since`) sont ignorées (sauf en vue Jour).
    func buckets(until: Date = .now, since: Date? = nil) -> [Date] {
        let current = start(of: until)
        var out = (0..<count).reversed().compactMap { Self.calendar.date(byAdding: component, value: -$0, to: current) }
        if self != .day, let since {
            let first = start(of: since)
            out = out.filter { $0 >= first }
        }
        return out.isEmpty ? [current] : out
    }

    /// Période qui contient `date`, parmi `buckets`.
    func bucket(for date: Date, in buckets: [Date]) -> Date? {
        let s = start(of: date)
        return buckets.contains(s) ? s : nil
    }

    /// Format des dates sous le graphique.
    var axisFormat: Date.FormatStyle {
        switch self {
        case .day, .week: return .dateTime.day().month(.abbreviated).locale(Theme.fr)
        case .month: return .dateTime.month(.abbreviated).locale(Theme.fr)
        case .year: return .dateTime.year().locale(Theme.fr)
        }
    }

    /// « Mardi 2 décembre », « Semaine du 1er décembre », « Décembre 2026 », « 2026 ».
    func label(_ date: Date) -> String {
        let cal = Self.calendar
        let current = start(of: .now)
        switch self {
        case .day:
            if cal.isDateInToday(date) { return "Aujourd’hui" }
            return date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Theme.fr)).capitalized(with: Theme.fr)
        case .week:
            if date == current { return "Cette semaine" }
            return "Semaine du " + date.formatted(.dateTime.day().month(.wide).locale(Theme.fr))
        case .month:
            if date == current { return "Ce mois-ci" }
            return date.formatted(.dateTime.month(.wide).year().locale(Theme.fr)).capitalized(with: Theme.fr)
        case .year:
            if date == current { return "Cette année" }
            return date.formatted(.dateTime.year().locale(Theme.fr))
        }
    }

    /// « la veille », « la semaine d'avant »… pour les écarts.
    var previousWord: String {
        switch self {
        case .day: return "la veille"
        case .week: return "la semaine d’avant"
        case .month: return "le mois d’avant"
        case .year: return "l’année d’avant"
        }
    }
}

/// Sélecteur Jour · Semaine · Mois · Année, le même sur tous les graphiques.
struct PeriodPicker: View {
    @Binding var period: ChartPeriod

    var body: some View {
        Picker("Période", selection: $period.animation(Motion.gentle)) {
            ForEach(ChartPeriod.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .sensoryFeedback(Haptic.change, trigger: period)
    }
}

extension ChartPeriod {
    /// Quelques dates régulièrement espacées parmi les points, pour les repères de l'axe.
    static func axisDates(_ dates: [Date], max: Int = 4) -> [Date] {
        guard dates.count > max, max > 1 else { return dates }
        let step = Double(dates.count - 1) / Double(max - 1)
        return (0..<max).map { dates[Int((Double($0) * step).rounded())] }
    }

    /// Moyenne par période de valeurs journalières (`days` : début de journée → valeur).
    /// Hors vue Jour, seuls comptent les jours depuis `since` (le début des données).
    func average(_ days: [Date: Int], buckets: [Date], since: Date? = nil) -> [DayPoint] {
        if self == .day { return buckets.map { DayPoint(date: $0, value: days[$0] ?? 0) } }
        let from = since.map { Self.calendar.startOfDay(for: $0) } ?? .distantPast
        var groups: [Date: [Int]] = [:]
        for (day, value) in days where day >= from {
            groups[start(of: day), default: []].append(value)
        }
        return buckets.map { b in
            let values = groups[b] ?? []
            return DayPoint(date: b, value: values.isEmpty ? 0 : values.reduce(0, +) / values.count)
        }
    }
}
