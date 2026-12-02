import WidgetKit
import SwiftUI
import ActivityKit

/// Séance en cours sur l'écran verrouillé et dans la Dynamic Island :
/// le chrono de la séance tout du long, et le compte à rebours pendant les repos.
struct RestLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestActivityAttributes.self) { context in
            RestLockScreenView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.55))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let palette = RestLockScreenView.palette(context.attributes)
            let state = context.state
            let resting = RestLockScreenView.isResting(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(resting ? "Repos" : "Séance")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.6))
                        Text(context.attributes.cardName)
                            .font(Typo.display(20))
                            .foregroundStyle(palette.b)
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Group {
                        if resting { RestTimerText(state: state, stale: context.isStale) }
                        else { SessionTimerText(state: state) }
                    }
                    .font(Typo.metric(34))
                    .foregroundStyle(.white)
                    .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        if resting { RestProgressBar(state: state, palette: palette) }
                        HStack {
                            Text(RestLockScreenView.line(context, resting: resting))
                                .lineLimit(1)
                            Spacer()
                            LiveSetButton(resting: resting, palette: palette)
                        }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                    }
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                Image(systemName: resting ? "timer" : "figure.strengthtraining.traditional")
                    .foregroundStyle(palette.b)
            } compactTrailing: {
                Group {
                    if resting { RestTimerText(state: state, stale: context.isStale) }
                    else { SessionTimerText(state: state) }
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(palette.b)
                .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: resting ? "timer" : "figure.strengthtraining.traditional")
                    .foregroundStyle(palette.b)
            }
            .keylineTint(palette.b)
        }
    }
}

struct RestLockScreenView: View {
    let context: ActivityViewContext<RestActivityAttributes>

    static func palette(_ a: RestActivityAttributes) -> CardPalette {
        CardPalette(a: a.hexA, b: a.hexB, c: a.hexC)
    }

    /// Repos en cours (sinon : chrono de séance).
    static func isResting(_ context: ActivityViewContext<RestActivityAttributes>) -> Bool {
        !context.isStale && context.state.end > context.state.start
    }

    /// « Ensuite : Tractions » pendant le repos ; l'exercice en cours sinon.
    static func line(_ context: ActivityViewContext<RestActivityAttributes>, resting: Bool) -> String {
        let state = context.state
        // La série à venir d'abord (« 100 kg × 6–8 ») : on prépare la barre sans ouvrir l'appli.
        let upcoming = [state.nextSet, state.next ?? state.exercise].compactMap { $0 }.joined(separator: " · ")
        if resting { return "Ensuite : \(upcoming)" }
        if context.isStale { return "C’est reparti : \(upcoming)" }
        return state.exercise
    }

    var body: some View {
        let palette = Self.palette(context.attributes)
        let resting = Self.isResting(context)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(resting ? "REPOS" : "SÉANCE") · \(context.attributes.cardName.uppercased())")
                        .font(.system(size: 12, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.7))
                    Text(Self.line(context, resting: resting))
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                Spacer()
                Group {
                    if resting { RestTimerText(state: context.state, stale: context.isStale) }
                    else { SessionTimerText(state: context.state) }
                }
                .font(Typo.metric(40))
                .foregroundStyle(.white)
            }
            if resting {
                RestProgressBar(state: context.state, palette: palette)
            }
            HStack(spacing: 4) {
                if resting {
                    Text("Séance")
                    SessionTimerText(state: context.state)
                }
                Spacer()
                // Valider sans déverrouiller : la série en cours, ou passer le repos.
                LiveSetButton(resting: resting, palette: palette)
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white.opacity(0.65))
        }
        .padding(16)
        .background(
            LinearGradient(colors: [palette.a.opacity(0.6), palette.c.opacity(0.35), .clear],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
    }
}

/// « ✓ Série » (ou « Passer » pendant le repos) : bouton de l'écran verrouillé et de la Dynamic Island.
struct LiveSetButton: View {
    let resting: Bool
    let palette: CardPalette

    var body: some View {
        Button(intent: LiveValidateSetIntent()) {
            Label(resting ? "Passer" : "Série", systemImage: resting ? "forward.end.fill" : "checkmark")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Capsule().fill(palette.a.opacity(0.55)))
                .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(resting ? "Passer le repos" : "Valider la série")
    }
}

/// Chrono de la séance, qui avance tout seul même appli fermée.
struct SessionTimerText: View {
    let state: RestActivityAttributes.ContentState

    var body: some View {
        Text(state.sessionStart ?? state.start, style: .timer)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
    }
}

/// Compte à rebours mis à jour par le système, même appli fermée.
struct RestTimerText: View {
    let state: RestActivityAttributes.ContentState
    let stale: Bool

    var body: some View {
        if stale || state.end <= .now {
            Text("0:00")
                .monospacedDigit()
        } else {
            Text(timerInterval: state.start...state.end, countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
    }
}

/// La « bulle » de repos qui se remplit, version barre.
struct RestProgressBar: View {
    let state: RestActivityAttributes.ContentState
    let palette: CardPalette

    var body: some View {
        ProgressView(timerInterval: state.start...max(state.start, state.end), countsDown: false) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.linear)
        .tint(palette.b)
    }
}
