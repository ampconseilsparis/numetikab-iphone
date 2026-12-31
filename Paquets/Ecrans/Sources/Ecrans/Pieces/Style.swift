import CoreText
import SwiftUI

// MARK: Les couleurs

extension Color {
    init(_ hexa: UInt32) {
        self.init(red: Double(hexa >> 16 & 0xFF) / 255, green: Double(hexa >> 8 & 0xFF) / 255, blue: Double(hexa & 0xFF) / 255)
    }

    static let nuit = Color(0x0B1A36)
    static let fond = Color(0xF2F5FC)
    static let encre = Color(0x152036)
    static let encreDouce = Color(0x2C3852)
    static let gris = Color(0x5A6577)
    static let chevron = Color(0x8C99B5)
    static let trait = Color(0xE6EBF5)
    static let bordure = Color(0xC3CEE4)
    static let marine = Color(0x122A4D)
    static let lien = Color(0x3B46C4)
    static let bleuPale = Color(0xE6EBF9)
    static let bleuVoile = Color(0xDFE6F5)

    /// Ce qui est là.
    static let vert = Color(0x16B7A7)
    static let vertFonce = Color(0x0B7A6F)
    static let vertPale = Color(0xD9F6F1)
    static let menthe = Color(0x5EEAD4)
    static let surligne = Color(0xB2EFE5)

    /// Ce qui avance chez le cabinet.
    static let violet = Color(0x7C8BFF)
    static let violetFonce = Color(0x4B57DB)
    static let violetPale = Color(0xEEF0FF)

    /// Ce qui manque, ou ce qu'on y perd.
    static let jaune = Color(0xFFE45C)
    static let ambre = Color(0xB26A00)
    static let ambreFonce = Color(0x8A5200)
    static let ambrePale = Color(0xFFF6E3)
    static let ambreClair = Color(0xFFF1D6)

    /// Sur la nuit.
    static let ciel = Color(0xDCE8FF)
    static let brume = Color(0xA9BCE2)
    static let voute = Color(0x20427A)
}

// MARK: Les polices

public enum Polices {
    /// À appeler une fois, au démarrage : les titres sont en Montserrat, le reste dans la police de l'iPhone.
    public static func installer() {
        for nom in ["Montserrat-SemiBold", "Montserrat-Bold"] {
            guard let url = Bundle.module.url(forResource: nom, withExtension: "ttf", subdirectory: "Polices") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

extension Font {
    static func titre(_ taille: CGFloat, _ style: TextStyle = .title3) -> Font { .custom("Montserrat-SemiBold", size: taille, relativeTo: style) }
}

/// Une taille au demi-point près, qui suit le réglage du texte de l'iPhone.
private struct Texte: ViewModifier {
    @ScaledMetric private var taille: CGFloat
    let graisse: Font.Weight
    let couleur: Color?

    init(_ taille: CGFloat, _ graisse: Font.Weight, _ couleur: Color?) {
        _taille = ScaledMetric(wrappedValue: taille, relativeTo: taille < 14 ? .footnote : .body)
        self.graisse = graisse
        self.couleur = couleur
    }

    func body(content: Content) -> some View {
        let ecrit = content.font(.system(size: taille, weight: graisse))
        if let couleur { ecrit.foregroundStyle(couleur) } else { ecrit }
    }
}

extension View {
    /// Sans couleur, le texte prend celle de son bouton.
    func texte(_ taille: CGFloat, _ graisse: Font.Weight = .regular, _ couleur: Color? = nil) -> some View {
        modifier(Texte(taille, graisse, couleur))
    }
}

// MARK: Les mouvements

extension Animation {
    /// Un glissé qui part vite et se pose doucement.
    static let glisse = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.46)
    static let bref = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.3)
    /// Le petit robot : il démarre, il roule, il freine.
    static let route = Animation.timingCurve(0.45, 0.05, 0.3, 1, duration: 1.1)
    /// Il attend une réponse : il part vite, puis de plus en plus doucement, sans jamais arriver avant elle.
    static let lente = Animation.timingCurve(0.1, 0.62, 0.3, 1, duration: 10)
}

// MARK: Les boutons

/// Le bouton principal : un seul par écran. Clair quand il est posé sur la nuit.
struct BoutonPrincipal: ButtonStyle {
    var hauteur: CGFloat = 58
    var clair = false
    @Environment(\.isEnabled) private var actif

    func makeBody(configuration: Configuration) -> some View {
        // Son nom tient sur une ligne, un peu plus petit s'il le faut.
        ViewThatFits(in: .horizontal) {
            configuration.label.texte(17, .semibold).lineLimit(1)
            configuration.label.texte(15.5, .semibold).lineLimit(1)
            configuration.label.texte(15.5, .semibold)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(clair ? Color.encre : .white)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: hauteur)
        .background((clair ? Color.white : .marine).opacity(actif ? 1 : 0.35), in: .rect(cornerRadius: 19))
        .contentShape(.rect(cornerRadius: 19))
        .enfonce(configuration.isPressed)
    }
}

/// À côté du principal, ou dessous.
struct BoutonSecond: ButtonStyle {
    var hauteur: CGFloat = 58
    var large = false
    @Environment(\.dynamicTypeSize) private var taille

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .texte(15.5, .semibold)
            .multilineTextAlignment(.center)
            // Il garde son nom sur une ligne : c'est le bouton principal qui prend la place qui reste.
            .fixedSize(horizontal: !large && taille < .xxLarge, vertical: false)
            .foregroundStyle(Color.marine)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: large ? .infinity : nil, minHeight: hauteur)
            .background(.white, in: .rect(cornerRadius: 19))
            .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(Color.bordure, lineWidth: 1.5) }
            .contentShape(.rect(cornerRadius: 19))
            .enfonce(configuration.isPressed)
    }
}

/// Dans une carte : « Photo », « Je ne l'ai pas ».
struct BoutonCarte: ButtonStyle {
    var plein = false
    /// À trois côte à côte : « Embaucher » rapetisse au lieu de se couper en deux.
    var serre = false

    func makeBody(configuration: Configuration) -> some View {
        Group {
            if serre {
                configuration.label.texte(15, .semibold).lineLimit(1).minimumScaleFactor(0.7)
            } else {
                ViewThatFits(in: .horizontal) {
                    configuration.label.texte(15, .semibold).lineLimit(1)
                    configuration.label.texte(13.5, .semibold).lineLimit(1)
                    configuration.label.texte(15, .semibold)
                }
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Color.marine)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(plein ? Color.bleuPale : .white, in: .rect(cornerRadius: 14))
        .overlay { if !plein { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.bordure, lineWidth: 1.5) } }
        .contentShape(.rect(cornerRadius: 14))
        .enfonce(configuration.isPressed)
    }
}

/// Un lien, avec une vraie place pour le doigt.
struct BoutonLien: ButtonStyle {
    var couleur = Color.lien

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .texte(15.5, .semibold)
            .multilineTextAlignment(.center)
            .foregroundStyle(couleur)
            .frame(minHeight: 44)
            .contentShape(.rect)
            .enfonce(configuration.isPressed)
    }
}

/// Une ligne entière qui se touche : elle fonce un instant sous le doigt.
struct BoutonLigne: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .background(configuration.isPressed ? Color.trait.opacity(0.6) : .clear)
    }
}

extension View {
    func enfonce(_ oui: Bool) -> some View {
        scaleEffect(oui ? 0.975 : 1).opacity(oui ? 0.86 : 1).animation(.easeOut(duration: 0.14), value: oui)
    }
}
