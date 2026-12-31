import ImageIO
import Noyau
import SwiftUI

/// Un papier pris, à la place qu'on lui donne : dessiné dans la démonstration, la vraie photo sur l'iPhone.
struct ImagePapier: View {
    let cliche: Cliche
    let place: CGSize
    /// Combien de mots compris sont allumés : le nom, la date, le total.
    var zones = 0
    @State private var image: UIImage?
    @State private var ratee = false

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
                    .overlay { MotsLus(mots: cliche.mots, allumes: zones) }
                    .clipShape(.rect(cornerRadius: 3))
                    .shadow(color: .black.opacity(0.42), radius: 16, y: 12)
            } else if !cliche.fichier.isEmpty, !ratee {
                RoundedRectangle(cornerRadius: 3).fill(.white)
            } else {
                // Plusieurs pages, un seul fichier : l'image ne se lit pas, le papier se dessine.
                FeuilletVue(feuillet: Feuillet(cliche.lecture), lu: zones > 0, zones: zones, zoom: FeuilletVue.zoom(place))
            }
        }
        .frame(width: place.width, height: place.height)
        // La photo brute d'abord, puis le papier remis droit.
        .task(id: cliche.fichier.count) {
            guard !cliche.fichier.isEmpty else { return }
            let lue = await Vignette.lire(cliche.fichier)
            guard !Task.isCancelled else { return }
            image = lue
            ratee = lue == nil
        }
    }
}

/// Les pages déjà prises d'un papier, en petit tas à gauche de la carte. Trois se voient, les autres sont dessous.
struct VignettesPile: View {
    let photos: [Prise.Photo]
    let cote: CGFloat
    private static let angles = [-5.0, 4, 0]

    var body: some View {
        let vues = Array(photos.suffix(3))
        ZStack {
            ForEach(Array(vues.enumerated()), id: \.element.id) { i, photo in
                ImagePapier(cliche: photo.apercu, place: CGSize(width: cote * 0.68, height: cote * 0.94))
                    .rotationEffect(.degrees(Self.angles[(i + 3 - vues.count) % 3]))
                    .offset(x: CGFloat(i + 1 - vues.count) * 5)
                    .transition(.scale(scale: 1.6).combined(with: .opacity))
            }
        }
        .frame(width: cote, height: cote)
        .accessibilityHidden(true)
    }
}

/// Une photo pèse douze millions de points : l'iPhone n'en garde que ce qui se voit.
nonisolated enum Vignette {
    @concurrent static func lire(_ fichier: Data) async -> UIImage? { CGImageSourceCreateWithData(fichier as CFData, nil).flatMap(reduire) }
    @concurrent static func lire(_ ou: URL) async -> UIImage? { CGImageSourceCreateWithURL(ou as CFURL, nil).flatMap(reduire) }

    private static func reduire(_ source: CGImageSource) -> UIImage? {
        let reglages: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 1100]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, reglages as CFDictionary).map { UIImage(cgImage: $0) }
    }
}
