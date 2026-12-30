import CoreGraphics
import Foundation
import Noyau

/// Plusieurs photos, un seul papier.
nonisolated enum Assemblage {
    /// Les pages d'un même papier. Son nom est sur la première, son total sur la dernière.
    @concurrent static func reunir(_ pages: [Cliche], connus: [String]) async -> Cliche {
        guard pages.count > 1, let une = pages.first else { return pages.first ?? Cliche(lecture: Lecture(nature: .document), refus: .vide) }
        let ordre = ranger(pages)
        var lecture = une.lecture
        lecture.folio = Folio()
        if !ordre.contains(where: \.lignes.isEmpty) { lecture = Lecture(pages: ordre.map(\.lignes), connus: connus) }
        var papier = Cliche(lecture: lecture, lignes: ordre.flatMap(\.lignes), origine: une.origine, pages: ordre.count)
        // Dans la démonstration, un papier dessiné n'a pas d'original.
        guard !une.fichier.isEmpty else { return papier }
        if let fichier = pdf(ordre.map(\.fichier)) { papier.fichier = fichier } else { papier.refus = .vide }
        return papier
    }

    /// Dans l'ordre qu'elles annoncent, si elles l'annoncent toutes. Une page reprise remplace la première prise.
    static func ranger(_ pages: [Cliche]) -> [Cliche] {
        guard Set(pages.map(\.lecture.folio.sur)).count == 1 else { return pages }
        var parNumero: [Int: Cliche] = [:]
        for p in pages {
            guard let numero = p.lecture.folio.numero else { return pages }
            parNumero[numero] = p
        }
        return parNumero.sorted { $0.key < $1.key }.map(\.value)
    }

    /// Chaque photo devient une page. Elle y entre telle quelle, sans perdre un seul point.
    static func pdf(_ photos: [Data]) -> Data? {
        let sortie = NSMutableData()
        guard let vers = CGDataConsumer(data: sortie as CFMutableData), let livre = CGContext(consumer: vers, mediaBox: nil, nil) else { return nil }
        for photo in photos {
            guard let source = CGDataProvider(data: photo as CFData),
                  let image = CGImage(jpegDataProviderSource: source, decode: nil, shouldInterpolate: true, intent: .defaultIntent), image.width > 0 else { return nil }
            // Large comme une feuille ordinaire, haute comme la photo.
            var feuille = CGRect(x: 0, y: 0, width: 595, height: 595 * CGFloat(image.height) / CGFloat(image.width))
            livre.beginPage(mediaBox: &feuille)
            livre.draw(image, in: feuille)
            livre.endPage()
        }
        livre.closePDF()
        return sortie as Data
    }
}
