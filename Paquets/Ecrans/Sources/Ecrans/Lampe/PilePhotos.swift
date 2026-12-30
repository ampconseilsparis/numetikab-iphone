import ImageIO
import Noyau
import SwiftUI

/// Les photos déjà prises. Tant qu'il photographie, un petit tas par papier à gauche du déclencheur. Ensuite, elles s'ouvrent en éventail sous la lampe.
struct PilePhotos: View {
    let espace: Espace
    /// Ce que cachent les boutons, sous le papier qu'il vise.
    let bas: CGFloat

    var body: some View {
        let tas = espace.prise.tas, vise = espace.prise.ouverte
        GeometryReader { g in
            ForEach(Posable.toutes(tas)) { f in
                Posee(photo: f.photo, place: vise ? .tas(f, g.size) : .eventail(f, g.size), depart: .lampe(g.size, bas: bas))
                    // En éventail, la première page est devant : c'est elle qui porte le nom.
                    .zIndex(Double(vise ? f.ordre : -f.ordre))
                    .transition(.asymmetric(insertion: .identity, removal: .opacity))
            }
            // Combien de pages dans celui-là. Une seule facture ouverte en éventail se compte d'un coup d'œil.
            ForEach(Posable.toutes(tas).filter { $0.page == 0 && $0.pages > 1 && (vise || $0.sur > 1) }) { f in
                let place = vise ? Place.tas(f, g.size) : .eventail(f, g.size)
                Text(vise ? String(f.pages) : Textes.Envoi.pages(f.pages)).font(.system(size: 12.5, weight: .bold)).monospacedDigit()
                    .foregroundStyle(Color.encre)
                    .contentTransition(.numericText())
                    .padding(.horizontal, 7)
                    .frame(minWidth: 22, minHeight: 22)
                    .background(Color.jaune, in: .capsule)
                    // Le dernier papier est près du bord : l'étiquette reste entière.
                    .position(x: min(place.coin.x, g.size.width - 44), y: place.coin.y)
                    .opacity((vise ? f.papier >= f.sur - 3 : f.papier < 5) ? 1 : 0)
                    .zIndex(1_000)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Une photo, et sa place : quelle page, de quel papier.
private struct Posable: Identifiable {
    var photo: Prise.Photo
    var papier: Int
    /// Combien de papiers en tout.
    var sur: Int
    var page: Int
    var pages: Int
    var ordre: Int
    var id: UUID { photo.id }

    static func toutes(_ tas: [[Prise.Photo]]) -> [Posable] {
        var feuilles: [Posable] = []
        for (i, papier) in tas.enumerated() {
            for (j, photo) in papier.enumerated() {
                feuilles.append(Posable(photo: photo, papier: i, sur: tas.count, page: j, pages: papier.count, ordre: feuilles.count))
            }
        }
        return feuilles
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

    /// Les trois derniers papiers, chacun son tas. Trois feuilles dépassent, les autres sont dessous.
    static func tas(_ f: Posable, _ s: CGSize) -> Place {
        let rang = max(0, f.papier - max(0, f.sur - 3))
        return Place(
            centre: CGPoint(x: 39 + CGFloat(rang) * 41, y: s.height - 66), echelle: 0.2, angle: [0, 6, -6][f.page % 3],
            visible: f.papier >= f.sur - 3 && f.page >= f.pages - 3
        )
    }

    /// Comme un jeu de cartes qu'on ouvre : une carte par papier, ses pages dépassent derrière. Au-delà de cinq, les autres sont dessous.
    static func eventail(_ f: Posable, _ s: CGSize) -> Place {
        // Un seul papier : ce sont ses pages qui s'ouvrent.
        let seul = f.sur == 1, i = seul ? f.page : f.papier, vues = min(seul ? f.pages : f.sur, 5), grand = FeuilletVue.grand
        let echelle = min(vues == 1 ? 0.85 : 0.76, max(0.42, (s.height - 315) / (grand.height * 1.12)))
        let t = vues == 1 ? 0 : CGFloat(min(i, vues - 1)) / CGFloat(vues - 1) * 2 - 1
        // Une carte penchée prend plus de place, et ses pages dépassent encore : tout tient dans l'écran.
        let ecart = min(s.width / 2 - (grand.width + grand.height * 0.18) * echelle / 2 - 14, CGFloat(vues - 1) * 36)
        let dessous = seul ? 0 : CGFloat(min(f.page, 2))
        return Place(
            centre: CGPoint(x: s.width / 2 + t * ecart + dessous * 4, y: 36 + grand.height * echelle / 2 + t * t * 12 - dessous * 5), echelle: echelle,
            angle: Double(t) * (vues == 2 ? 5 : 10) + Double(dessous) * 1.5, visible: i < vues && (seul || f.page < 3)
        )
    }

    /// Son coin en haut à droite.
    var coin: CGPoint {
        let grand = FeuilletVue.grand, x = grand.width * echelle / 2 - 6, y = 6 - grand.height * echelle / 2, a = CGFloat(angle) * .pi / 180
        return CGPoint(x: centre.x + x * cos(a) - y * sin(a), y: centre.y + x * sin(a) + y * cos(a))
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
