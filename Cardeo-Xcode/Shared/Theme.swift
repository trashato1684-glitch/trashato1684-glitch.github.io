import SwiftUI

// MARK: - Couleurs

extension Color {
    init(hex: String) {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: clean).scanHexInt64(&value)
        self.init(red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }
}

enum Theme {
    static let ink = Color(hex: "050507")
    static let positive = Color(hex: "30D158")
    static let warning = Color(hex: "FFD60A")
    static let negative = Color(hex: "FF453A")
    static let secondary = Color.white.opacity(0.6)
    // Palette Cardeo : noir profond + couleurs saturées.
    static let ember = Color(hex: "FF3B1F")        // rouge-orangé
    static let sun = Color(hex: "FFD43B")          // jaune
    static let electric = Color(hex: "1E2BFF")     // bleu électrique
    static let ultramarine = Color(hex: "2E14D9")
    static let violet = Color(hex: "7B2CFF")
    static let magenta = Color(hex: "E81E8C")
    static let cyan = Color(hex: "19C3FF")
    static let lilac = Color(hex: "D9A6FF")
    /// Fond des écrans principaux : bleu électrique, violet et rouge-orangé en haut, magenta en bas.
    static let aurora: [Color] = [electric, violet, ember, magenta]
    static let fr = Locale(identifier: "fr_FR")

    /// Deux arrondis seulement : les panneaux, cartes et grandes bulles…
    static let panelRadius: CGFloat = 28
    /// …et les petits éléments (vignettes, pastilles, jours de la semaine).
    static let smallRadius: CGFloat = 14
    /// Une seule marge sur les côtés de chaque page, alignée sur les boutons de la barre du haut (✕, réglages).
    static let margin: CGFloat = 16
}

struct CardPalette {
    let a: Color
    let b: Color
    let c: Color

    init(a: String, b: String, c: String) {
        self.a = Color(hex: a)
        self.b = Color(hex: b)
        self.c = Color(hex: c)
    }

    /// Couleurs du fond « aurore » d'un écran de carte.
    var aurora: [Color] { [a, c, a, b] }
}

// MARK: - Fonds

/// Fond sombre avec halos de couleur en haut et en bas (pour que le verre ait quelque chose à refléter).
/// Dégradé maillé dont les points dérivent lentement : les couleurs bougent sans aucun motif.
struct LivingGradient: View {
    /// 9 couleurs, ligne par ligne (3 × 3).
    let colors: [Color]
    var speed: Double = 1
    var amplitude: Float = 0.1
    var animated: Bool = true
    /// Instant figé du mouvement (vidéo de partage, image par image). nil = le dégradé vit seul.
    var time: Double? = nil

    var body: some View {
        if let time {
            MeshGradient(width: 3, height: 3, points: Self.points(t: Float(time * speed), a: amplitude), colors: colors)
        } else {
            // 20 images par seconde : le mouvement est lent, l'œil ne voit pas la différence, la batterie si.
            DecorativeTimeline(fps: 20, animated: animated) { _, clock in
                let t = Float((clock * speed).truncatingRemainder(dividingBy: 20_000))
                MeshGradient(width: 3, height: 3, points: Self.points(t: t, a: amplitude), colors: colors)
            }
        }
    }

    /// Les coins restent fixes ; les points des bords glissent le long du bord ; le centre flotte.
    static func points(t: Float, a: Float) -> [SIMD2<Float>] {
        func s(_ f: Float, _ p: Float) -> Float { sin(t * f + p) * a }
        return [
            SIMD2(0, 0), SIMD2(0.5 + s(0.31, 0), 0), SIMD2(1, 0),
            SIMD2(0, 0.5 + s(0.27, 1)), SIMD2(0.5 + s(0.23, 2), 0.5 + s(0.29, 3)), SIMD2(1, 0.5 + s(0.33, 4)),
            SIMD2(0, 1), SIMD2(0.5 + s(0.25, 5), 1), SIMD2(1, 1)
        ]
    }
}

/// Fond des écrans : grands champs de couleur saturée en haut qui plongent dans le noir,
/// et une touche de couleur en bas (pour que le verre ait quelque chose à refléter).
struct AuroraBackground: View {
    var colors: [Color] = Theme.aurora
    /// Intensité des couleurs (1 = normal). Monte pendant un swipe.
    var glow: Double = 1
    /// Luminosité du fond (1 = normal). Plus bas sur les decks, pour que les cartes ressortent :
    /// le haut s'assombrit fortement, le bas garde un peu de couleur pour les boutons en verre.
    var intensity: Double = 1

    private var key: String { colors.map { "\($0)" }.joined(separator: ",") }

    var body: some View {
        let c = colors
        let topI = intensity
        let lowI = intensity.squareRoot()
        let top = min(1, 0.95 * glow * topI)
        ZStack {
            Theme.ink
            LivingGradient(colors: [
                c[0].opacity(top), c[1 % c.count].opacity(top), c[2 % c.count].opacity(top),
                c[1 % c.count].opacity(0.4 * glow * topI), Theme.ink, c[0].opacity(0.3 * glow * topI),
                c[3 % c.count].opacity(0.55 * glow * lowI), Theme.ink.opacity(0.9), c[2 % c.count].opacity(0.45 * glow * lowI)
            ], speed: 2.4, amplitude: 0.3)
            .id(key)
            .transition(.opacity)
        }
        .ignoresSafeArea()
        // Changement de carte dans un deck : fondu long et doux, pour que le passage d'un univers
        // de couleurs à un autre reste agréable, quelles que soient les couleurs choisies.
        .animation(.easeInOut(duration: 0.9), value: key)
    }
}

/// Dégradé vivant d'une carte : ses trois couleurs se mélangent et bougent lentement.
/// Légèrement transparent, pour voir la carte de dessous à travers.
struct CardGradient: View {
    let palette: CardPalette
    var animated: Bool = true
    /// Instant figé du mouvement (vidéo de partage). nil = le dégradé vit seul.
    var time: Double? = nil

    var body: some View {
        ZStack {
            LivingGradient(colors: [
                palette.b, palette.a, palette.c,
                palette.a, palette.c, palette.a,
                palette.c, palette.a, palette.b
            ], speed: 1.8, amplitude: 0.24, animated: animated, time: time)
            .opacity(0.9)
            LinearGradient(colors: [.white.opacity(0.2), .clear],
                           startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.4))
        }
    }
}

/// Dégradé gris pour une carte déjà jouée.
struct PlayedGradient: View {
    var body: some View {
        LinearGradient(colors: [Color(white: 0.46), Color(white: 0.3)], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay(LinearGradient(colors: [.white.opacity(0.2), .clear], startPoint: .top, endPoint: .center))
    }
}

extension EnvironmentValues {
    /// Faux pour les cartes du fond d'une pile : leur ombre est cachée par les cartes de devant,
    /// on ne la calcule donc pas (deux grandes ombres floues par carte, à chaque image du glissement).
    @Entry var cardShadowVisible: Bool = true
}

extension View {
    /// Habillage commun des cartes de deck : coins continus, liseré lumineux, ombre colorée.
    func cardSurface(glow: Color, radius: CGFloat = Theme.panelRadius) -> some View {
        modifier(CardSurface(glow: glow, radius: radius))
    }
}

struct CardSurface: ViewModifier {
    let glow: Color
    let radius: CGFloat
    @Environment(\.cardShadowVisible) private var shadowVisible

    func body(content: Content) -> some View {
        content
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.12)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
            // Ombre sombre qui détache la carte du fond, puis halo coloré plus léger par-dessus.
            // Portée par une forme fixe derrière la carte (et non par son contenu animé) :
            // elle n'est pas recalculée à chaque image. Évidée au centre pour garder la transparence.
            .background {
                // Rien n'est dessiné pour les cartes du fond (pas seulement rendu invisible).
                ZStack {
                if shadowVisible {
                    ZStack {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(.black)
                            .shadow(color: .black.opacity(0.6), radius: 22, y: 14)
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(.black)
                            .shadow(color: glow.opacity(0.3), radius: 30, y: 18)
                    }
                    .compositingGroup()
                    .mask {
                        Rectangle()
                            .padding(-120)
                            .overlay {
                                RoundedRectangle(cornerRadius: radius, style: .continuous)
                                    .blendMode(.destinationOut)
                            }
                            .compositingGroup()
                    }
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
                }
                .animation(.easeOut(duration: 0.25), value: shadowVisible)
            }
    }
}

extension View {
    /// Panneau en Liquid Glass.
    func glassPanel(radius: CGFloat = Theme.panelRadius, tint: Color? = nil) -> some View {
        self.glassEffect(tint.map { Glass.regular.tint($0.opacity(0.18)) } ?? Glass.regular,
                         in: .rect(cornerRadius: radius))
    }
}

// MARK: - Bouton crayon

/// Petit bouton rond en verre « modifier », placé à côté des grands titres.
struct EditGlyph: View {
    var body: some View {
        Image(systemName: "pencil")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .glassEffect(.regular.interactive(), in: .circle)
    }
}

/// Bouton rond en verre « Decks » (une pile de cartes), à côté du titre des decks :
/// il ouvre la page où l'on choisit et compose ses decks.
struct DeckGlyph: View {
    var body: some View {
        Image(systemName: "rectangle.stack.fill")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .glassEffect(.regular.interactive(), in: .circle)
    }
}

// MARK: - Typographie

/// Une seule échelle pour toute l'appli.
/// Titres et noms de cartes : medium. Titres de section : semibold. Chiffres : light. Étiquettes : medium.
enum Typo {
    /// Échelle unique des titres (Futura Bold) : ces quatre tailles, et aucune autre, dans l'appli.
    /// Les images de partage (stories, cartes partagées) gardent leurs propres tailles, faites pour leur format.
    /// Très grands chiffres : chrono, compte à rebours, note de séance.
    static let hero: CGFloat = 104
    /// Noms de cartes (decks et pages des cartes), nom de l'exercice en séance, moments forts.
    static let large: CGFloat = 56
    /// Titres de pages et de blocs, grands chiffres dans un bloc.
    static let medium: CGFloat = 40
    /// Titres de fiches et de petites pages.
    static let small: CGFloat = 28

    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .medium) }
    static func tracking(_ size: CGFloat) -> CGFloat { -size * 0.04 }
    /// Titres de pages, noms de cartes et chiffres : une seule typo grasse, partout.
    /// TEST (2 déc.) : SF Pro Expanded Black (largeur 150, épaisseur maximale), fournie avec iOS.
    /// Pour revenir à Futura Bold : passer `useExpanded` à false.
    static let useExpanded = false
    static let displayFontName = "Futura-Bold"
    static func display(_ size: CGFloat) -> Font {
        useExpanded ? .system(size: size, weight: .black).width(.expanded) : .custom(displayFontName, fixedSize: size)
    }
    /// La même typo, pour UIKit (barre de navigation, grands titres à interligne serré).
    static func displayUIFont(_ size: CGFloat) -> UIFont {
        if useExpanded { return .systemFont(ofSize: size, weight: .black, width: .expanded) }
        return UIFont(name: displayFontName, size: size) ?? .systemFont(ofSize: size, weight: .bold)
    }
    /// Sous un grand titre, le bas des lettres (le « p » de Upper) frôlait la ligne de dessous :
    /// on ajoute un peu d'air entre les deux (valeur négative = espace en plus).
    static func titleTrim(_ size: CGFloat) -> CGFloat { -size * 0.12 }
    static func displayTracking(_ size: CGFloat) -> CGFloat { useExpanded ? -size * 0.02 : -size * 0.01 }
    static let section = Font.system(size: 20, weight: .semibold)
    /// Chiffres (notes, poids, séances…) : la même typo grasse que les titres, pour une identité cohérente.
    static func metric(_ size: CGFloat) -> Font { display(size) }
    /// Chiffres sur les cartes des decks.
    static func cardMetric(_ size: CGFloat) -> Font { display(size) }
    static let eyebrow = Font.system(size: 12, weight: .semibold)
    static let label = Font.system(size: 12, weight: .medium)
    static let body = Font.system(size: 16, weight: .regular)
    static let subtitle = Font.system(size: 16, weight: .regular)
}

/// Petit titre en capitales espacées au-dessus d'un grand titre.
struct Eyebrow: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased(with: Theme.fr))
            .font(Typo.eyebrow)
            .tracking(1.4)
            .foregroundStyle(Theme.secondary)
    }
}

/// Apparition en douceur (fondu + montée), avec un délai pour enchaîner les blocs en cascade.
/// Pas de flou : un flou posé sur un bloc empêche ses bulles en verre de voir le fond derrière elles,
/// elles s'affichaient sombres le temps de l'animation puis changeaient d'un coup.
struct Reveal: ViewModifier {
    let delay: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 22)
            .onAppear {
                withAnimation(Motion.gentle.delay(delay)) { shown = true }
            }
    }
}

extension View {
    func reveal(_ step: Int = 0) -> some View { modifier(Reveal(delay: Double(step) * 0.06)) }
}

struct SectionHeader: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(Typo.section)
            .tracking(-0.4)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
    }
}

struct LargeTitle: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(Typo.display(Typo.medium))
                .tracking(Typo.displayTracking(Typo.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let subtitle {
                Text(subtitle)
                    .font(Typo.subtitle)
                    .foregroundStyle(Theme.secondary)
                    .contentTransition(.numericText())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Petite tuile de statistique en verre.
struct StatTile: View {
    let label: String
    let value: String
    var unit: String = ""
    var note: String? = nil
    var noteColor: Color = Theme.secondary
    var tint: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(Typo.label)
                .foregroundStyle(Theme.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(Typo.metric(30))
                    .contentTransition(.numericText())
                    .tracking(Typo.displayTracking(30))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if !unit.isEmpty {
                    Text(unit.uppercased())
                        .font(.system(size: 11, weight: .medium))
                        .tracking(1.2)
                        .opacity(0.7)
                }
            }
            if let note {
                Text(note)
                    .font(Typo.label)
                    .foregroundStyle(noteColor)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        // Toutes les tuiles d'une même rangée prennent la hauteur de la plus haute.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassPanel(radius: Theme.panelRadius, tint: tint)
    }
}

// MARK: - Flamme de série (forme « Goutte »)

// MARK: - Formats

enum Fmt {
    static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    static func rest(_ seconds: Int) -> String {
        if seconds >= 60 && seconds % 60 == 0 { return "\(seconds / 60) min" }
        if seconds > 60 { return "\(seconds / 60) min \(seconds % 60)" }
        return "\(seconds) s"
    }

    static func kg(_ value: Double) -> String {
        Int(value.rounded()).formatted(.number.locale(Theme.fr))
    }

    static func weight(_ value: Double) -> String {
        if value == 0 { return "—" }
        return value.formatted(.number.precision(.fractionLength(0...1)).locale(Theme.fr))
    }

    static func dayLong(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Theme.fr)).capitalized(with: Theme.fr)
    }

    static func weekday(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).locale(Theme.fr))
    }
}
