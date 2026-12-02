import SwiftUI

/// L'icône de chaque carte (SF Symbols).
enum MotifKind: String, CaseIterable, Identifiable {
    case push
    case pull
    case legs
    case upper
    case lower
    case breath
    case night
    case grain

    var id: String { rawValue }

    var label: String {
        switch self {
        case .push: return "Élan"
        case .pull: return "Ondes"
        case .legs: return "Colonnes"
        case .upper: return "Rayons"
        case .lower: return "Vagues"
        case .breath: return "Souffle"
        case .night: return "Nuit"
        case .grain: return "Trame"
        }
    }

    /// Univers d'une carte : celui qu'on a choisi, sinon celui par défaut.
    static func of(_ card: Card) -> MotifKind {
        if let raw = card.motif, let kind = MotifKind(rawValue: raw) { return kind }
        return Self.card(card.key)
    }

    static func card(_ key: String) -> MotifKind {
        switch key {
        case "push": return .push
        case "pull": return .pull
        case "legs": return .legs
        case "upper": return .upper
        case "lower": return .lower
        case "rest1": return .breath
        case "rest2": return .night
        default: return .grain
        }
    }

    /// Icône SF Symbols de la carte.
    var symbol: String {
        switch self {
        case .push: return "arrow.up.forward"
        case .pull: return "arrow.down.backward"
        case .legs: return "figure.step.training"
        case .upper: return "figure.arms.open"
        case .lower: return "figure.cooldown"
        case .breath: return "wind"
        case .night: return "moon.stars"
        case .grain: return "fork.knife"
        }
    }
}
