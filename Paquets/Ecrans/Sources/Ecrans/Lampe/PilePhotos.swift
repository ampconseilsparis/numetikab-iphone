import ImageIO
import Noyau
import SwiftUI

/// Les photos déjà prises. Tant qu'il photographie, un petit tas à gauche du déclencheur. Ensuite, elles s'ouvrent en éventail sous la lampe.
struct PilePhotos: View {
    let espace: Espace
    /// Ce que cachent les boutons, sous le papier qu'il vise.
    let bas: CGFloat

    var body: some View {
        let pile = espace.prise.pile, vise = espace.prise.ouverte
        GeometryReader { g in
            ForEach(Array(pile.enumerated()), id: \.element.id) { i, photo in
                Posee(photo: photo, place: vise ? .tas(i, sur: pile.count, g.size) : .eventail(i, sur: pile.count, g.size), depart: .lampe(g.size, bas: bas))
                    // En éventail, la première page est devant : c'est elle qui porte le nom.
                    .zIndex(Double(vise ? i : -i))
                    .transition(.asymmetric(insertion: .identity, removal: .opacity))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Où se pose une photo.
private struct Place {
    var centre: CGPoint
    var echelle: CGFloat
    var angle = 0.0
    var visible = true

    /// Là où était le papier au moment du déclic.
    static func lampe(_ s: CGSize, bas: CGFloat) -> Place {
        let echelle = PapierEnPlace.echelle(s.height, .net, bas: bas)
        return Place(centre: CGPoint(x: s.width / 2, y: 27 + PapierEclaire.hauteur(.net) * echelle / 2), echelle: echelle)
    }

    /// Trois feuilles dépassent, les autres sont dessous.
    static func tas(_ i: Int, sur n: Int, _ s: CGSize) -> Place {
        Place(centre: CGPoint(x: 50, y: s.height - 66), echelle: 0.22, angle: [0, 5, -5][i % 3], visible: i >= n - 3)
    }

    /// Comme un jeu de cartes qu'on ouvre. Au-delà de cinq, les autres sont dessous.
    static func eventail(_ i: Int, sur n: Int, _ s: CGSize) -> Place {
        let vues = min(n, 5), grand = FeuilletVue.grand
        let echelle = min(vues == 1 ? 0.85 : 0.76, max(0.42, (s.height - 315) / (grand.height * 1.12)))
        let t = vues == 1 ? 0 : CGFloat(min(i, vues - 1)) / CGFloat(vues - 1) * 2 - 1
        let ecart = min(s.width / 2 - grand.width * echelle / 2 - 14, CGFloat(vues - 1) * 36)
        return Place(centre: CGPoint(x: s.width / 2 + t * ecart, y: 36 + grand.height * echelle / 2 + t * t * 12), echelle: echelle, angle: Double(t) * (vues == 2 ? 5 : 10), visible: i < vues)
    }
}

/// Une photo part de la lampe, et va se poser.
private struct Posee: View {
    let photo: Prise.Photo
    let place: Place
    let depart: Place
    @State private var arrivee = false
    @Environment(\.pose) private var immobile

    var body: some View {
        let ou = arrivee || immobile ? place : depart
        Miniature(cliche: photo.apercu, lu: !photo.cliches.isEmpty)
            .scaleEffect(ou.echelle)
            .rotationEffect(.degrees(ou.angle))
            .position(ou.centre)
            .opacity(ou.visible ? 1 : 0)
            .onAppear { withAnimation(.glisse) { arrivee = true } }
    }
}

/// Le papier dessiné dans la démonstration, la vraie photo sur l'iPhone.
private struct Miniature: View {
    let cliche: Cliche
    let lu: Bool
    @State private var image: UIImage?

    var body: some View {
        if cliche.fichier.isEmpty {
            FeuilletVue(feuillet: Feuillet(cliche.lecture), lu: lu)
        } else {
            RoundedRectangle(cornerRadius: 8).fill(.white)
                .overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } }
                .clipShape(.rect(cornerRadius: 8))
                .shadow(color: .black.opacity(0.42), radius: 16, y: 12)
                .frame(width: FeuilletVue.grand.width, height: FeuilletVue.grand.height)
                // La photo brute d'abord, puis le papier remis droit.
                .task(id: cliche.fichier.count) {
                    if let vignette = await Vignette.lire(cliche.fichier) { image = vignette }
                }
        }
    }
}

/// Une photo pèse douze millions de points : l'iPhone n'en garde que ce qui se voit.
nonisolated enum Vignette {
    @concurrent static func lire(_ fichier: Data) async -> UIImage? { CGImageSourceCreateWithData(fichier as CFData, nil).flatMap(reduire) }
    @concurrent static func lire(_ ou: URL) async -> UIImage? { CGImageSourceCreateWithURL(ou as CFURL, nil).flatMap(reduire) }

    private static func reduire(_ source: CGImageSource) -> UIImage? {
        let reglages: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 700]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, reglages as CFDictionary).map { UIImage(cgImage: $0) }
    }
}
