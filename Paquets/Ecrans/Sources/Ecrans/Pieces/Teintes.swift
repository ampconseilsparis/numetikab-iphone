import Noyau
import SwiftUI

// MARK: Les couleurs des pochettes et des cartes

extension Color {
    /// Ce qui manque : la case jaune.
    static let manque = Color(0xFFD21F)
    /// Une réponse qu'on attend de lui.
    static let rose = Color(0xE11D5B)
    /// Le bois de la table, derrière l'appareil photo.
    static let table = Color(0x241408)
    /// La nuit derrière les cartes et le quai.
    static let nuitDuQuai = Color(0x0D1738)
    /// Le papier est net : ses coins, et ce qui vient d'être rangé.
    static let mentheVive = Color(0x7DFFE0)
}

extension Pochette {
    var nom: String {
        switch self {
        case .releves: Textes.Accueil.releves
        case .achats: Textes.Accueil.achats
        case .documents: Textes.Accueil.documents
        case .cabinet: Textes.Accueil.cabinet
        }
    }

    var fond: Color {
        switch self {
        case .releves: Color(0x2459F0)
        case .achats: Color(0x6C40F2)
        case .documents: Color(0xFFC531)
        case .cabinet: Color(0x2CCFAB)
        }
    }

    /// Ce qui s'écrit dessus.
    var encre: Color {
        switch self {
        case .releves, .achats: .white
        case .documents: Color(0x2F2200)
        case .cabinet: Color(0x06352B)
        }
    }
}

/// Une carte et son ciel, derrière le dessin.
struct Habit: Hashable {
    let fond: Color
    let ciel: Color

    init(_ fond: UInt32, _ ciel: UInt32) {
        self.fond = Color(fond)
        self.ciel = Color(ciel)
    }
}

extension AFaire {
    var habit: Habit {
        switch quoi {
        case .papiers(let f):
            switch f.nature {
            case .releve: Habit(0x5A3CC8, 0xDDD0FF)
            case .ticketZ: Habit(0xC0341A, 0xFFD9CF)
            case .document: Habit(0x2B3FAE, 0xD5DCFF)
            default: Self.duFournisseur(f.nom)
            }
        case .question: Habit(0xAB1F55, 0xFFD0DE)
        case .lettre: Habit(0x2B3FAE, 0xD5DCFF)
        case .heures: Habit(0x0B6B72, 0xC2EEF0)
        case .annee: Habit(0x4A3A9C, 0xDCD6FF)
        }
    }

    /// Un fournisseur garde toujours la même couleur.
    private static func duFournisseur(_ nom: String) -> Habit {
        let couleurs = [Habit(0x1B7440, 0xD2EDC9), Habit(0x0B62AE, 0xC9E5FB), Habit(0xA84C07, 0xFFE2A0)]
        return couleurs[nom.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % couleurs.count]
    }
}

// MARK: Les gros titres

/// La police de l'iPhone, large et très grasse. Sa taille suit le réglage du texte.
private struct Gros: ViewModifier {
    @ScaledMetric private var taille: CGFloat
    let couleur: Color?

    init(_ taille: CGFloat, _ couleur: Color?) {
        _taille = ScaledMetric(wrappedValue: taille, relativeTo: .title2)
        self.couleur = couleur
    }

    func body(content: Content) -> some View {
        let ecrit = content.font(.system(size: taille, weight: .heavy).width(.expanded))
        if let couleur { ecrit.foregroundStyle(couleur) } else { ecrit }
    }
}

extension View {
    func gros(_ taille: CGFloat, _ couleur: Color? = nil) -> some View { modifier(Gros(taille, couleur)) }
}

// MARK: La forme d'une pochette

/// Une pochette en carton : deux coins ronds en haut, et l'encoche où le pouce attrape les papiers.
nonisolated struct FormePochette: Shape {
    var coins: CGFloat = 17
    /// Le rayon de l'encoche, et de combien son centre passe au-dessus du bord : plus il monte, moins elle descend.
    var encoche: CGFloat = 12
    var dessus: CGFloat = 5
    /// Les coins du bas. Zéro quand elle descend sous le bord de l'écran.
    var pied: CGFloat = 17

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(coins, pied), AnimatablePair(encoche, dessus)) }
        set {
            coins = newValue.first.first
            pied = newValue.first.second
            encoche = newValue.second.first
            dessus = newValue.second.second
        }
    }

    func path(in r: CGRect) -> Path {
        let tour = min(r.width, r.height) / 2, haut = min(coins, tour), bas = min(pied, tour)
        let e = min(encoche, r.width / 5), d = min(max(0, dessus), e), m = r.midX
        return Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY + haut))
            p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.minX + haut, y: r.minY), radius: haut)
            if e > 0 {
                // Le cercle coupe le bord un peu avant et un peu après le milieu.
                let penche = asin(Double(d / e))
                p.addLine(to: CGPoint(x: m - (e * e - d * d).squareRoot(), y: r.minY))
                p.addArc(center: CGPoint(x: m, y: r.minY - d), radius: e, startAngle: .radians(.pi - penche), endAngle: .radians(penche), clockwise: true)
            }
            p.addLine(to: CGPoint(x: r.maxX - haut, y: r.minY))
            p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY + haut), radius: haut)
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - bas))
            p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.maxX - bas, y: r.maxY), radius: bas)
            p.addLine(to: CGPoint(x: r.minX + bas, y: r.maxY))
            p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY - bas), radius: bas)
            p.closeSubpath()
        }
    }
}
