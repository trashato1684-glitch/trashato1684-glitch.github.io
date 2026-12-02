import SwiftUI

// MARK: - Fond d'une carte selon sa catégorie

/// Hypertrophie : la carte pleine, aux couleurs qui bougent. Cardio : le pouls lumineux.
/// (Les cartes Focus ont leur vague, voir BreathTide.)
struct CardSkin: View {
    let palette: CardPalette
    var category: CardCategory = .muscu
    var animated: Bool = true

    var body: some View {
        if category == .cardio {
            CardioPulse(palette: palette, animated: animated)
        } else {
            CardGradient(palette: palette, animated: animated)
        }
    }
}

// MARK: - Cardio : le pouls

/// Fond des cartes Cardio : un tracé de pouls lumineux, aux couleurs de la carte, défile dans le haut
/// de la carte (au-dessus des textes), comme sur un moniteur cardiaque. Sa pointe dessine le tracé
/// et, à chaque battement, un halo de lumière s'allume autour d'elle (72 battements par minute).
/// Le fond reprend les couleurs de la carte en haut et plonge dans le noir, pour que le tracé ressorte.
struct CardioPulse: View {
    let palette: CardPalette
    var animated: Bool = true

    /// Battements par minute.
    static let bpm: Double = 72
    /// Largeur d'un battement (part de la largeur de la carte).
    static let cycleWidth: Double = 0.62
    /// Pointe du tracé (part de la largeur) : au-delà, rien n'est encore dessiné.
    static let head: Double = 0.84
    /// Hauteur de la ligne de base (part de la hauteur, depuis le haut).
    static let baseline: Double = 0.4

    var body: some View {
        ZStack {
            Theme.ink
            LinearGradient(colors: [palette.a.opacity(0.85), palette.c.opacity(0.42), Theme.ink.opacity(0)],
                           startPoint: .topLeading, endPoint: UnitPoint(x: 0.5, y: 1))
            RadialGradient(colors: [palette.b.opacity(0.3), .clear],
                           center: UnitPoint(x: 0.9, y: 0.05), startRadius: 0, endRadius: 300)
            // Seul le tracé est redessiné à chaque image (le fond ne bouge pas).
            // 60 images/s : le tracé défile, il doit glisser sans à-coups ; seule la carte du dessus l'anime.
            DecorativeTimeline(fps: 60, animated: animated) { _, clock in
                Canvas { ctx, size in
                    Self.draw(in: &ctx, size: size, clock: clock, palette: palette)
                }
            }
            // Reflet clair au sommet, comme les autres cartes.
            LinearGradient(colors: [.white.opacity(0.14), .clear],
                           startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.35))
        }
    }

    // MARK: Dessin

    private static func draw(in ctx: inout GraphicsContext, size: CGSize, clock: TimeInterval, palette: CardPalette) {
        guard size.width > 0, size.height > 0 else { return }
        let cycles = clock * bpm / 60
        let amplitude = min(size.height * 0.18, 80)
        let y0 = size.height * baseline
        let headX = size.width * head
        let trace = path(size: size, offset: cycles, amplitude: amplitude, y0: y0)

        // Position de la pointe sur le tracé, et battement (vif juste après le pic, puis s'éteint).
        let headU = cycles + head / cycleWidth
        let headY = y0 - ecg(frac(headU)) * amplitude
        let beat = exp(-frac(headU - 0.335) * 7)

        // Halo qui bat autour de la pointe.
        let haloR = 90 + 70 * beat
        ctx.fill(Path(ellipseIn: CGRect(x: headX - haloR, y: headY - haloR, width: haloR * 2, height: haloR * 2)),
                 with: .radialGradient(Gradient(colors: [palette.b.opacity(0.18 + 0.4 * beat), .clear]),
                                       center: CGPoint(x: headX, y: headY), startRadius: 0, endRadius: haloR))

        // Lueur floue sous le tracé.
        ctx.drawLayer { glow in
            glow.addFilter(.blur(radius: 7))
            glow.stroke(trace,
                        with: .linearGradient(Gradient(colors: [palette.b.opacity(0), palette.b.opacity(0.9)]),
                                              startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: headX, y: 0)),
                        style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
        }
        // Le tracé net : s'efface vers la gauche, blanc à la pointe.
        ctx.stroke(trace,
                   with: .linearGradient(Gradient(stops: [
                        .init(color: palette.b.opacity(0), location: 0),
                        .init(color: palette.b, location: 0.55),
                        .init(color: .white, location: 1)
                   ]), startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: headX, y: 0)),
                   style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

        // La pointe.
        let dot: CGFloat = 4 + 1.5 * beat
        ctx.fill(Path(ellipseIn: CGRect(x: headX - dot * 3, y: headY - dot * 3, width: dot * 6, height: dot * 6)),
                 with: .radialGradient(Gradient(colors: [.white.opacity(0.7), palette.b.opacity(0)]),
                                       center: CGPoint(x: headX, y: headY), startRadius: 0, endRadius: dot * 3))
        ctx.fill(Path(ellipseIn: CGRect(x: headX - dot, y: headY - dot, width: dot * 2, height: dot * 2)),
                 with: .color(.white))
    }

    /// Le tracé, de la gauche de la carte jusqu'à la pointe. Les points sont pris à des positions fixes
    /// de chaque battement (et pas tous les n points à l'écran) : le pic garde exactement la même hauteur
    /// pendant qu'il défile, sans scintiller.
    private static func path(size: CGSize, offset: Double, amplitude: Double, y0: Double) -> Path {
        let cw = size.width * cycleWidth
        let startU = offset
        let endU = offset + head / cycleWidth
        func point(_ u: Double) -> CGPoint {
            CGPoint(x: (u - offset) * cw, y: y0 - ecg(frac(u)) * amplitude)
        }
        var p = Path()
        p.move(to: point(startU))
        var c = floor(startU)
        while c <= endU {
            for k in knots {
                let u = c + k
                if u <= startU { continue }
                if u >= endU { break }
                p.addLine(to: point(u))
            }
            c += 1
        }
        p.addLine(to: point(endU))
        return p
    }

    private static func frac(_ x: Double) -> Double { x - floor(x) }

    /// Un battement (0…1) : petite onde P, complexe QRS (le pic), onde T, puis la ligne plate.
    static func ecg(_ u: Double) -> Double {
        func bump(_ c: Double, _ w: Double, _ h: Double) -> Double {
            let d = (u - c) / w
            return h * exp(-d * d)
        }
        func spike(_ c: Double, _ half: Double, _ h: Double) -> Double {
            let d = abs(u - c)
            return d < half ? h * (1 - d / half) : 0
        }
        return bump(0.14, 0.035, 0.12)
            + spike(0.30, 0.025, -0.14)
            + spike(0.335, 0.02, 1.0)
            + spike(0.37, 0.025, -0.32)
            + bump(0.6, 0.06, 0.2)
    }

    /// Positions des points dans un battement : un pas régulier, plus chaque angle du pic.
    private static let knots: [Double] = {
        var k = Array(stride(from: 0.0, to: 1.0, by: 0.02))
        k += [0.275, 0.30, 0.315, 0.325, 0.335, 0.345, 0.355, 0.37, 0.395]
        return Array(Set(k.map { ($0 * 1000).rounded() / 1000 })).sorted()
    }()
}
