import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import Noyau
import PDFKit
import Vision

/// Un papier redressé et lu, prêt à partir.
nonisolated struct Tire: Sendable {
    /// Ce qui part au cabinet.
    var fichier: Data
    /// Ce qui se montre à l'écran.
    var image: Data
    var lecture: Lecture
    /// Tout ce qui est écrit, de haut en bas.
    var lignes: [String] = []
    /// Où sont les mots compris, entre 0 et 1, depuis le haut à gauche.
    var mots: [CGRect] = []
    var pages = 1
    var refus: Envoi.Refus?
}

/// Redresse les papiers et lit ce qui est écrit dessus. Tout se passe sur l'iPhone.
nonisolated enum Lecteur {
    /// Un mot, ou un bout de ligne, et sa place : entre 0 et 1, depuis le haut à gauche.
    nonisolated struct Mot: Equatable, Sendable {
        var texte: String
        var cadre: CGRect
    }

    // MARK: Une photo

    /// Chaque papier de la photo, découpé et remis droit.
    @concurrent static func tirer(_ photo: Data, plusieurs: Bool, connus: [String]) async -> [Tire] {
        guard let image = CIImage(data: photo, options: [.applyOrientationProperty: true]) else { return [Tire(fichier: photo, image: photo, lecture: rien, refus: .illisible)] }
        let papiers = Quadrilatere.chercher(VNImageRequestHandler(ciImage: image), plusieurs: plusieurs)
        let droits = papiers.isEmpty ? [image] : papiers.map { redresser(image, $0) }
        var tires: [Tire] = []
        for d in droits {
            let jpeg = encoder(d)
            tires.append(await lireImage(jpeg, fichier: jpeg, connus: connus))
        }
        return tires
    }

    private static func redresser(_ image: CIImage, _ q: Quadrilatere) -> CIImage {
        let e = image.extent
        let place = { (p: CGPoint) in CGPoint(x: e.minX + p.x * e.width, y: e.maxY - p.y * e.height) }
        let filtre = CIFilter.perspectiveCorrection()
        filtre.inputImage = image
        filtre.topLeft = place(q.hautGauche)
        filtre.topRight = place(q.hautDroite)
        filtre.bottomRight = place(q.basDroite)
        filtre.bottomLeft = place(q.basGauche)
        return filtre.outputImage ?? image
    }

    /// Assez grand pour lire les petites lignes, assez léger pour partir en 4G.
    private static func encoder(_ image: CIImage) -> Data {
        let long = max(image.extent.width, image.extent.height), echelle = min(1, 2600 / max(1, long))
        let reduite = image.transformed(by: CGAffineTransform(scaleX: echelle, y: echelle))
        let espace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let qualite = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        return CIContext().jpegRepresentation(of: reduite, colorSpace: espace, options: [qualite: 0.82]) ?? Data()
    }

    private static func lireImage(_ image: Data, fichier: Data, connus: [String]) async -> Tire {
        var demande = RecognizeTextRequest()
        demande.recognitionLevel = .accurate
        demande.recognitionLanguages = [Locale.Language(identifier: "fr-FR")]
        // Les noms de fournisseurs et les montants ne sont pas des mots du dictionnaire.
        demande.usesLanguageCorrection = false
        demande.customWords = connus
        let lus = (try? await demande.perform(on: image)) ?? []
        var mots: [Mot] = [], sure: Float = 0
        for o in lus {
            guard let t = o.topCandidates(1).first else { continue }
            let c = o.boundingBox.verticallyFlipped().cgRect
            mots.append(Mot(texte: t.string, cadre: c))
            sure += t.confidence
        }
        let illisible = mots.count < 3 || sure / Float(mots.count) < 0.32
        return comprendre(mots, Tire(fichier: fichier, image: image, lecture: rien, refus: illisible ? .illisible : nil), connus: connus)
    }

    // MARK: Un fichier

    @concurrent static func lire(_ fichier: Data, connus: [String]) async -> Tire {
        var tire = Tire(fichier: fichier, image: Data(), lecture: rien)
        if fichier.isEmpty { tire.refus = .vide }
        if fichier.count > FileEnvoi.octetsMax { tire.refus = .tropLourd }
        guard tire.refus == nil else { return tire }

        if let pdf = PDFDocument(data: fichier) {
            tire.pages = pdf.pageCount
            guard pdf.pageCount <= FileEnvoi.pagesMax else {
                tire.refus = .tropDePages
                return tire
            }
            // Le nom est sur la première page, le total sur la dernière.
            guard !pdf.isLocked, let premiere = pdf.page(at: 0), let derniere = pdf.page(at: pdf.pageCount - 1) else {
                tire.refus = .illisible
                return tire
            }
            tire.image = premiere.thumbnail(of: CGSize(width: 1240, height: 1754), for: .mediaBox).jpegData(compressionQuality: 0.85) ?? Data()
            let mots = ecrits(premiere)
            var lu = tire
            if mots.count < 3 {
                lu = await lireImage(tire.image, fichier: fichier, connus: connus)
            } else {
                lu = comprendre(mots, tire, suite: premiere === derniere ? [] : ecrits(derniere), connus: connus)
            }
            lu.pages = pdf.pageCount
            // Il a toutes ses pages : rien à demander de plus.
            lu.lecture.folio = Folio()
            return lu
        }
        if let source = CGImageSourceCreateWithData(fichier as CFData, nil), CGImageSourceGetCount(source) > 0 {
            guard let premier = await tirer(fichier, plusieurs: false, connus: connus).first else { return tire }
            return premier
        }
        // Un tableau, une archive : le cabinet sait l'ouvrir, pas le téléphone.
        return tire
    }

    /// Le texte d'une page, sans passer par une image : il est exact.
    private static func ecrits(_ page: PDFPage) -> [Mot] {
        let b = page.bounds(for: .mediaBox)
        guard b.width > 0, b.height > 0 else { return [] }
        return (page.selection(for: b)?.selectionsByLine() ?? []).compactMap { s in
            guard let texte = s.string, !texte.allSatisfy(\.isWhitespace) else { return nil }
            let c = s.bounds(for: page)
            return Mot(texte: texte, cadre: CGRect(x: (c.minX - b.minX) / b.width, y: (b.maxY - c.maxY) / b.height, width: c.width / b.width, height: c.height / b.height))
        }
    }

    // MARK: Comprendre

    private static let rien = Lecture(nature: .facture)

    private static func comprendre(_ mots: [Mot], _ tire: Tire, suite: [Mot] = [], connus: [String]) -> Tire {
        var t = tire
        t.lignes = lignes(mots) + lignes(suite)
        t.lecture = Lecture(lignes: t.lignes, connus: connus)
        t.mots = mots.filter { compris($0, t.lecture) }.map(\.cadre)
        return t
    }

    /// Les bouts posés à la même hauteur font une seule ligne : « Total TTC » à gauche, « 214,60 » à droite.
    static func lignes(_ mots: [Mot]) -> [String] {
        var rangs: [[Mot]] = []
        for m in mots.sorted(by: { $0.cadre.midY < $1.cadre.midY }) {
            if let voisin = rangs.last?.last, abs(voisin.cadre.midY - m.cadre.midY) < min(voisin.cadre.height, m.cadre.height) * 0.6 {
                rangs[rangs.count - 1].append(m)
            } else {
                rangs.append([m])
            }
        }
        return rangs.map { r in r.sorted { $0.cadre.minX < $1.cadre.minX }.map(\.texte).joined(separator: " ") }
    }

    /// Ce que le robot surligne : le nom, la date, le montant.
    private static func compris(_ m: Mot, _ l: Lecture) -> Bool {
        if let total = l.montant, Lecture(lignes: [m.texte]).montant == total { return true }
        if let jour = l.jour, Jour(lu: m.texte) == jour { return true }
        guard let nom = l.fournisseur else { return false }
        return m.texte.simplifie.contains(nom.simplifie)
    }
}
