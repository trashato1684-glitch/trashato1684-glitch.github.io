import SwiftUI
import CoreMotion
import Observation

/// Inclinaison du téléphone, lissée, entre -1 et 1 sur chaque axe.
/// Un seul capteur partagé, allumé seulement quand une vue qui en a besoin est à l'écran.
@Observable
final class Tilt {
    static let shared = Tilt()

    /// Gauche/droite (-1 … 1).
    private(set) var x: Double = 0
    /// Avant/arrière (-1 … 1).
    private(set) var y: Double = 0

    private let manager = CMMotionManager()
    @ObservationIgnored private var users = 0
    @ObservationIgnored private var reference: CMAttitude?

    private init() {}

    func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable else { return }
        reference = nil
        manager.deviceMotionUpdateInterval = 1.0 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let attitude = motion.attitude
            // La position dans laquelle on tient le téléphone au départ sert de « zéro ».
            if let reference = self.reference {
                attitude.multiply(byInverseOf: reference)
            } else {
                self.reference = attitude.copy() as? CMAttitude
                return
            }
            let maxAngle = 0.35 // ≈ 20°
            let tx = max(-1, min(1, attitude.roll / maxAngle))
            let ty = max(-1, min(1, attitude.pitch / maxAngle))
            // Lissage : le reflet glisse, il ne tremble pas.
            self.x += (tx - self.x) * 0.18
            self.y += (ty - self.y) * 0.18
        }
    }

    func stop() {
        users = max(0, users - 1)
        guard users == 0 else { return }
        manager.stopDeviceMotionUpdates()
        reference = nil
        x = 0
        y = 0
    }
}

/// Fait réagir une carte à l'inclinaison du téléphone : un reflet de lumière glisse sur le verre
/// et la carte pivote très légèrement, comme un objet posé dans la main.
struct TiltReactive: ViewModifier {
    var active: Bool = true
    var radius: CGFloat = 34
    /// Angle maximal de la carte, en degrés.
    var maxRotation: Double = 4
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let on = active && !reduceMotion
        let tilt = Tilt.shared
        let tx = on ? tilt.x : 0
        let ty = on ? tilt.y : 0
        content
            .overlay {
                if on {
                    TiltSheen(x: tx, y: ty, radius: radius)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .rotation3DEffect(.degrees(ty * -maxRotation), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
            .rotation3DEffect(.degrees(tx * maxRotation), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
            .onAppear { if on { tilt.start() } }
            .onDisappear { if on { tilt.stop() } }
            .onChange(of: on) { _, now in now ? tilt.start() : tilt.stop() }
    }
}

/// Reflet de lumière : une bande claire qui traverse la carte selon l'inclinaison,
/// et un liseré plus brillant du côté tourné vers la lumière.
struct TiltSheen: View {
    let x: Double
    let y: Double
    let radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        // Le reflet part du coin opposé à l'inclinaison.
        let center = UnitPoint(x: 0.5 - x * 0.6, y: 0.35 - y * 0.5)
        ZStack {
            shape.fill(
                RadialGradient(colors: [.white.opacity(0.32), .white.opacity(0.08), .clear],
                               center: center, startRadius: 0, endRadius: 260)
            )
            .blendMode(.plusLighter)
            shape.strokeBorder(
                AngularGradient(colors: [.white.opacity(0.9), .white.opacity(0.1), .white.opacity(0.05),
                                         .white.opacity(0.1), .white.opacity(0.9)],
                                center: .center,
                                angle: .degrees(atan2(y, x) * 180 / .pi + 225)),
                lineWidth: 1.2
            )
            .opacity(min(1, 0.35 + (abs(x) + abs(y)) * 0.6))
        }
        .compositingGroup()
    }
}

extension View {
    /// Reflet et légère rotation selon l'inclinaison du téléphone (désactivé avec « Réduire les animations »).
    func tiltReactive(_ active: Bool = true, radius: CGFloat = 34) -> some View {
        modifier(TiltReactive(active: active, radius: radius))
    }
}
