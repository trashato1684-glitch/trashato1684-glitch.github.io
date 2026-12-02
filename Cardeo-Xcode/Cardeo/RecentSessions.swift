import SwiftUI
import SwiftData

/// « Dernières séances » : ouvert en touchant la bande des jours du Fitness Deck.
/// Chaque séance avec ses moments forts : note, durée, volume, progrès face à la fois d'avant, records.
struct RecentSessionsView: View {
    @Query(sort: \SessionLog.date, order: .reverse) private var logs: [SessionLog]
    @Query private var setLogs: [SetLog]
    @Query(sort: \Card.position) private var cards: [Card]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let recent = Array(logs.prefix(15))
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    LargeTitle(title: "Dernières séances",
                               subtitle: recent.isEmpty ? "Ta première séance apparaîtra ici"
                                    : "\(thisWeekCount) cette semaine · \(logs.count) au total")
                        .padding(.top, 8)
                        .reveal(0)
                    ForEach(Array(recent.enumerated()), id: \.element.persistentModelID) { i, log in
                        let card = cards.first { $0.key == log.cardKey }
                        Group {
                            if let card {
                                NavigationLink { PlayedCardView(card: card, log: log) } label: {
                                    sessionPanel(log, card: card)
                                }
                                .buttonStyle(.plain)
                            } else {
                                sessionPanel(log, card: nil)
                            }
                        }
                        .reveal(min(i, 6) + 1)
                    }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .background(AuroraBackground())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Fermer")
                }
            }
        }
    }

    private var thisWeekCount: Int { logs.filter { $0.date >= Week.start() }.count }

    // MARK: Une séance

    private func sessionPanel(_ log: SessionLog, card: Card?) -> some View {
        let palette = card?.palette ?? CardPalette(a: "7B2CFF", b: "D9A6FF", c: "1E2BFF")
        let highlights = Self.highlights(for: log, card: card, logs: logs, setLogs: setLogs)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(log.cardName)
                        .font(Typo.display(Typo.small))
                        .tracking(Typo.displayTracking(Typo.small))
                    Text(Fmt.dayLong(log.date) + " · \(max(1, log.durationSeconds / 60)) min")
                        .font(.system(size: 13, weight: .medium))
                        .opacity(0.8)
                }
                Spacer()
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text("\(log.score)")
                        .font(Typo.metric(30))
                        .monospacedDigit()
                    Text("/100")
                        .font(.system(size: 11, weight: .semibold))
                        .opacity(0.6)
                }
            }
            if !highlights.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(highlights, id: \.text) { h in
                        HStack(spacing: 8) {
                            Image(systemName: h.symbol)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(h.color)
                                .frame(width: 18)
                            Text(h.text)
                                .font(.system(size: 14, weight: .semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                Theme.ink
                CardGradient(palette: palette, animated: false).opacity(0.55)
                LinearGradient(colors: [.clear, .black.opacity(0.35)], startPoint: .top, endPoint: .bottom)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous)
            .strokeBorder(.white.opacity(0.18), lineWidth: 1))
    }

    // MARK: Moments forts

    struct Highlight {
        let symbol: String
        let text: String
        let color: Color
    }

    /// Records battus, progrès face à la séance d'avant de la même carte, volume et séries.
    static func highlights(for log: SessionLog, card: Card?, logs: [SessionLog], setLogs: [SetLog]) -> [Highlight] {
        var out: [Highlight] = []
        if card?.isRest == true {
            out.append(Highlight(symbol: "wind", text: "\(max(1, log.durationSeconds / 60)) min de méditation", color: Theme.cyan))
            return out
        }
        // Records : la meilleure série de chaque exercice comparée à tout ce qui précède.
        let today = setLogs.filter { $0.date == log.date && $0.cardKey == log.cardKey }
        let byExercise = Dictionary(grouping: today) { Progression.key($0.exercise) }
        var records: [(name: String, kg: Double, reps: Int)] = []
        for (key, sets) in byExercise {
            guard let best = sets.max(by: { Progression.e1RM($0) < Progression.e1RM($1) }), best.kg > 0 else { continue }
            let before = setLogs.filter { $0.date < log.date && Progression.key($0.exercise) == key }
                .map { Progression.e1RM($0) }.max()
            if let before, Progression.e1RM(best) > before + 0.01 {
                records.append((best.exercise, best.kg, best.reps))
            }
        }
        for r in records.sorted(by: { $0.kg > $1.kg }).prefix(2) {
            out.append(Highlight(symbol: "trophy.fill", text: "Record : \(r.name) · \(Fmt.weight(r.kg)) kg × \(r.reps)",
                                 color: Theme.sun))
        }
        if records.count > 2 {
            let more: Int = records.count - 2
            let label: String = more > 1 ? "autres records" : "autre record"
            out.append(Highlight(symbol: "trophy.fill", text: "+\(more) \(label)", color: Theme.sun))
        }
        // Progrès face à la fois d'avant sur la même carte.
        if let previous = logs.first(where: { $0.cardKey == log.cardKey && $0.date < log.date }), previous.volume > 0 {
            let diff = log.volume - previous.volume
            if diff >= 1 {
                out.append(Highlight(symbol: "arrow.up.right", text: "+\(Fmt.weight(diff)) kg soulevés vs la fois d’avant",
                                     color: Theme.positive))
            } else if previous.durationSeconds - log.durationSeconds >= 60 {
                let faster: Int = (previous.durationSeconds - log.durationSeconds) / 60
                out.append(Highlight(symbol: "bolt.fill", text: "\(faster) min plus rapide que la fois d’avant",
                                     color: Theme.positive))
            }
        }
        // Le volume et les séries.
        if log.volume > 0 {
            out.append(Highlight(symbol: "scalemass.fill", text: "\(Fmt.kg(log.volume)) kg soulevés · \(log.setsDone)/\(log.setsTotal) séries",
                                 color: .white.opacity(0.8)))
        } else if log.setsTotal > 0 {
            out.append(Highlight(symbol: "checkmark.circle.fill", text: "\(log.setsDone)/\(log.setsTotal) séries",
                                 color: .white.opacity(0.8)))
        }
        return out
    }
}
