import SwiftUI
import Observation

/// Petit message d'information en bas de l'écran, au-dessus de la barre d'onglets (« Séance vide : rien n'a été enregistré »),
/// qui disparaît tout seul. Pas de bouton à toucher, pas de confirmation à donner.
@MainActor
@Observable
final class AppToast {
    static let shared = AppToast()

    struct Message: Identifiable, Equatable {
        let id = UUID()
        let text: String
        let symbol: String
    }

    private(set) var current: Message?

    func show(_ text: String, symbol: String = "info.circle.fill") {
        let message = Message(text: text, symbol: symbol)
        withAnimation(Motion.standard) { current = message }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            if current?.id == message.id { withAnimation(Motion.standard) { current = nil } }
        }
    }
}

struct AppToastView: View {
    let message: AppToast.Message

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: message.symbol)
                .font(.system(size: 15, weight: .semibold))
            Text(message.text)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(2)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .frame(minHeight: 44)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, Theme.margin)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .accessibilityElement(children: .combine)
    }
}
