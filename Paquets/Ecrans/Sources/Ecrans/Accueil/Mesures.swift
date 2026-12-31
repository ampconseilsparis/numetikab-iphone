import Noyau
import SwiftUI

/// Les places de l'accueil. Tout se compte depuis le coin de l'écran entier, barre d'état comprise.
struct Mesures {
    let ecran: CGSize
    /// Sous la barre d'état.
    let haut: CGFloat
    /// Au-dessus du trait de l'iPhone.
    let bas: CGFloat
    /// La hauteur du clavier. Zéro quand il est fermé.
    let clavier: CGFloat
    /// Le client a choisi un très grand texte : les cartes prennent plus de place.
    let grandTexte: Bool
    /// L'une des deux plus grandes tailles ordinaires : l'en-tête et la petite carte ont une ligne de plus.
    let texteLarge: Bool

    init(_ g: GeometryProxy, _ taille: DynamicTypeSize) {
        let marges = g.safeAreaInsets
        ecran = CGSize(width: g.size.width, height: g.size.height + marges.top + marges.bottom)
        haut = max(24, marges.top)
        // Le clavier pousse la marge du bas : le trait de l'iPhone, lui, ne dépasse jamais 40.
        clavier = marges.bottom > 60 ? marges.bottom : 0
        bas = clavier > 0 ? 34 : max(16, marges.bottom)
        grandTexte = taille.isAccessibilitySize
        texteLarge = taille >= .xxLarge
    }

    /// Un iPhone étroit, ou peu haut.
    var etroit: Bool { ecran.width <= 385 }
    var court: Bool { ecran.height <= 760 }

    // MARK: Le quai

    /// Le haut du quai.
    var quai: CGFloat { ecran.height - bas - 88 }
    var bordDuQuai: CGFloat { etroit ? 6 : 7 }
    var milieuDuQuai: CGFloat { etroit ? 74 : 82 }
    var bouton: CGFloat { etroit ? 78 : 86 }
    var rond: CGPoint { CGPoint(x: ecran.width / 2, y: quai + 43) }

    var largeurPochette: CGFloat { (ecran.width - bordDuQuai * 2 - milieuDuQuai - 16) / 4 }

    /// Le devant d'une pochette, sans les papiers qui dépassent.
    func tuile(_ p: Pochette) -> CGRect {
        let rang: CGFloat = switch p {
        case .releves: 0
        case .achats: 1
        case .documents: 2
        case .cabinet: 3
        }
        let x = bordDuQuai + rang * (largeurPochette + 4) + (rang > 1 ? milieuDuQuai + 4 : 0)
        return CGRect(x: x, y: quai + 22, width: largeurPochette, height: 64)
    }

    /// Une pochette ouverte : du haut de l'écran jusqu'en bas, derrière le quai.
    var pochette: CGRect { CGRect(x: 0, y: haut - 4, width: ecran.width, height: ecran.height - haut + 4) }
    /// Ce qui s'y lit : jusqu'au quai, ou jusqu'au clavier.
    var dedans: CGFloat { (clavier > 0 ? ecran.height - clavier : quai) - haut + 4 }

    // MARK: Les cartes

    /// La petite carte, au-dessus du quai.
    var petite: CGRect {
        let h: CGFloat = grandTexte ? 134 : texteLarge ? 110 : 86
        return CGRect(x: 12, y: quai - 14 - h, width: ecran.width - 24, height: h)
    }

    /// La hauteur des réponses, sous la grande carte. Une question a deux rangées de boutons.
    func reponses(_ rangees: Int) -> CGFloat {
        let h: CGFloat = rangees > 1 ? (grandTexte ? 72 : 55) : grandTexte ? 78 : 62
        return h * CGFloat(rangees) + 9 * CGFloat(rangees - 1)
    }

    func grande(_ reponses: CGFloat) -> CGRect {
        let y = haut + 84
        return CGRect(x: 18, y: y, width: ecran.width - 36, height: quai - 26 - reponses - y)
    }

    /// Le dos d'une carte : sans réponse dessous, il descend plus bas.
    var dos: CGRect { grande(-12) }

    // MARK: Le papier

    /// Le cadre pointillé où poser un papier.
    var vide: CGRect {
        // En grand texte, l'en-tête a jusqu'à trois lignes.
        let y = haut + (grandTexte ? 104 : texteLarge ? 98 : 82), h = max(120, petite.minY - 26 - y), l = min(ecran.width * 0.78, h * 0.72)
        return CGRect(x: (ecran.width - l) / 2, y: y, width: l, height: h)
    }
    /// Le papier lui-même, entre ses coins.
    var cadre: CGRect { vide.insetBy(dx: 14, dy: 16) }
    /// Quand une question se pose, il remonte : le panneau prend le bas de l'écran.
    var remonte: CGRect {
        let h = min(cadre.height, ecran.height * 0.3)
        return CGRect(x: 24, y: haut + 66, width: ecran.width - 48, height: h)
    }
}

/// Où s'en va une carte : au bouton rond si le papier est promis, à gauche si c'est pour plus tard, sinon dans sa pochette.
enum Sort: Hashable {
    case rond, gauche
    case pochette(Pochette)
}
