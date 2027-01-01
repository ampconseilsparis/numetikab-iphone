import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import Noyau
import Vision

/// Les quatre coins d'un papier, entre 0 et 1, depuis le haut à gauche de l'image.
nonisolated struct Quadrilatere: Equatable, Sendable {
    var hautGauche: CGPoint
    var hautDroite: CGPoint
    var basDroite: CGPoint
    var basGauche: CGPoint

    init(_ hautGauche: CGPoint, _ hautDroite: CGPoint, _ basDroite: CGPoint, _ basGauche: CGPoint) {
        self.hautGauche = hautGauche
        self.hautDroite = hautDroite
        self.basDroite = basDroite
        self.basGauche = basGauche
    }

    /// Vision compte depuis le bas.
    init(_ o: VNRectangleObservation) {
        let r = { (p: CGPoint) in CGPoint(x: p.x, y: 1 - p.y) }
        hautGauche = r(o.topLeft)
        hautDroite = r(o.topRight)
        basDroite = r(o.bottomRight)
        basGauche = r(o.bottomLeft)
    }

    var coins: [CGPoint] { [hautGauche, hautDroite, basDroite, basGauche] }

    /// La part de l'image qu'il occupe.
    var aire: CGFloat {
        let c = coins
        var double: CGFloat = 0
        for i in 0..<4 {
            let a = c[i], b = c[(i + 1) % 4]
            double += a.x * b.y - b.x * a.y
        }
        return abs(double) / 2
    }

    var centre: CGPoint { CGPoint(x: coins.map(\.x).reduce(0, +) / 4, y: coins.map(\.y).reduce(0, +) / 4) }

    /// Plus haut que large, dans une image de trois sur quatre. Un écran, un clavier, un ordinateur ouvert sont couchés.
    var debout: Bool {
        let c = coins
        let cote = { (a: CGPoint, b: CGPoint) in hypot((a.x - b.x) * 3, (a.y - b.y) * 4) }
        return cote(c[0], c[1]) + cote(c[3], c[2]) < 1.1 * (cote(c[0], c[3]) + cote(c[1], c[2]))
    }

    /// Ce point est-il posé dessus ?
    func couvre(_ p: CGPoint) -> Bool {
        let c = coins
        let cotes = (0..<4).map { i in
            let a = c[i], b = c[(i + 1) % 4]
            return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
        }
        return cotes.allSatisfy { $0 >= 0 } || cotes.allSatisfy { $0 <= 0 }
    }

    /// Presque au même endroit.
    func proche(de autre: Quadrilatere, a marge: CGFloat) -> Bool {
        zip(coins, autre.coins).allSatisfy { hypot($0.x - $1.x, $0.y - $1.y) < marge }
    }

    /// Les mots posés dessus.
    func siens(_ mots: [Mot]) -> [Mot] { mots.filter { couvre(CGPoint(x: $0.cadre.midX, y: $0.cadre.midY)) } }

    /// Un papier de comptes est écrit. Un carnet fermé, un téléphone, un carreau, non : au plus une ombre sur leur bord.
    func ecrit(_ mots: [Mot]) -> Bool { siens(mots).count >= 3 }

    /// Des lignes dépassent du bord : le papier est mal découpé. Une seule, c'est peut-être celle du papier d'à côté.
    func coupe(_ mots: [Mot]) -> Bool { depassent(mots) > 1 }

    func depassent(_ mots: [Mot]) -> Int {
        mots.count { m in
            let marge = m.cadre.width / 10
            let debut = CGPoint(x: m.cadre.minX + marge, y: m.cadre.midY), fin = CGPoint(x: m.cadre.maxX - marge, y: m.cadre.midY)
            return m.texte.count > 3 && couvre(debut) != couvre(fin)
        }
    }

    // MARK: Chercher

    /// Ce qui a la forme d'un papier. Devant une table vide, Vision en montre un quand même : on ne le croit que s'il en est sûr.
    static func reperer(_ image: VNImageRequestHandler, plusieurs: Bool) -> [Quadrilatere] {
        let entier = VNDetectDocumentSegmentationRequest(), autour = VNDetectRectanglesRequest()
        autour.maximumObservations = 6
        autour.minimumConfidence = 0.6
        autour.minimumAspectRatio = 0.2
        autour.minimumSize = 0.15
        try? image.perform(plusieurs ? [entier, autour] : [entier])
        guard let sur = entier.results?.first, sur.confidence >= 0.5 else { return [] }
        let papier = Quadrilatere(sur)
        guard papier.aire > 0.08 else { return [] }
        guard plusieurs else { return [papier] }
        // Les papiers posés à côté comptent aussi. Un tableau dessiné sur la facture, non.
        let voisins = (autour.results ?? []).map(Quadrilatere.init).filter { !papier.couvre($0.centre) && !$0.couvre(papier.centre) }
        // De haut en bas, puis de gauche à droite.
        return ([papier] + voisins).sorted { a, b in
            abs(a.hautGauche.y - b.hautGauche.y) > 0.15 ? a.hautGauche.y < b.hautGauche.y : a.hautGauche.x < b.hautGauche.x
        }
    }

    /// Les papiers d'une photo, à découper. Ce qui est posé à côté sans rien d'écrit dessus n'en est pas un.
    static func chercher(_ image: CIImage, plusieurs: Bool) -> [Quadrilatere] {
        let demande = VNImageRequestHandler(ciImage: image), formes = reperer(demande, plusieurs: plusieurs)
        guard let grand = formes.max(by: { $0.aire < $1.aire }) else { return [] }
        let mots = Mot.lire(demande, vite: true), ecrits = formes.filter { $0.ecrit(mots) }
        let papiers = (ecrits.isEmpty ? [grand] : ecrits).map { $0.coupe(mots) ? $0.dePres(image) : $0 }
        // Il en resterait un coupé : la photo part entière, rien ne se perd.
        return papiers.contains { $0.coupe(mots) } ? [] : papiers
    }

    /// Le même papier, cherché de plus près.
    private func dePres(_ image: CIImage) -> Quadrilatere {
        let points = coins.reduce(CGRect(origin: centre, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
        let c = points.insetBy(dx: -0.12, dy: -0.12).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        let cadre = Quadrilatere(CGPoint(x: c.minX, y: c.minY), CGPoint(x: c.maxX, y: c.minY), CGPoint(x: c.maxX, y: c.maxY), CGPoint(x: c.minX, y: c.maxY))
        guard let trouve = Self.reperer(VNImageRequestHandler(ciImage: cadre.redresser(image)), plusieurs: false).first else { return self }
        let mieux = cadre.dedans(trouve)
        return mieux.couvre(centre) ? mieux : self
    }

    // MARK: Découper

    /// Le papier tout seul, remis droit.
    func redresser(_ image: CIImage) -> CIImage {
        let e = image.extent
        let place = { (p: CGPoint) in CGPoint(x: e.minX + p.x * e.width, y: e.maxY - p.y * e.height) }
        let filtre = CIFilter.perspectiveCorrection()
        filtre.inputImage = image
        filtre.topLeft = place(hautGauche)
        filtre.topRight = place(hautDroite)
        filtre.bottomRight = place(basDroite)
        filtre.bottomLeft = place(basGauche)
        return filtre.outputImage ?? image
    }

    /// Le papier découpé. Une page photographiée sur un écran garde le noir qui l'entoure, et reste de travers : on la cherche une seconde fois, dans ce
    /// qui vient d'être découpé. Dès qu'un mot resterait dehors, on n'y touche pas : ce sont peut-être deux tickets. L'horloge de l'ordinateur ne compte pas.
    func decouper(_ image: CIImage) -> CIImage {
        let coupe = redresser(image), demande = VNImageRequestHandler(ciImage: coupe)
        guard let page = Self.reperer(demande, plusieurs: false).first, page.aire > 0.25, page.aire < 0.93, page.entoureeDeNoir(coupe) else { return coupe }
        let mots = Mot.lire(demande, vite: true), siens = page.siens(mots)
        // Depuis la photo, et pas depuis la découpe : sans la vraie perspective, la page ressortirait étirée.
        return page.ecrit(mots) && !page.coupe(mots) && mots.allSatisfy { siens.contains($0) || $0.horloge } ? dedans(page).redresser(image) : coupe
    }

    /// Ce qui a été trouvé dans la découpe, remis à sa place dans l'image entière.
    func dedans(_ q: Quadrilatere) -> Quadrilatere {
        let c = coins
        let a = CGPoint(x: c[1].x - c[2].x, y: c[1].y - c[2].y), b = CGPoint(x: c[3].x - c[2].x, y: c[3].y - c[2].y)
        let s = CGPoint(x: c[0].x - c[1].x + c[2].x - c[3].x, y: c[0].y - c[1].y + c[2].y - c[3].y)
        let aire: CGFloat = a.x * b.y - b.x * a.y
        guard abs(aire) > 1e-6 else { return self }
        let g: CGFloat = (s.x * b.y - b.x * s.y) / aire, h: CGFloat = (a.x * s.y - s.x * a.y) / aire
        let droite = CGPoint(x: c[1].x - c[0].x + g * c[1].x, y: c[1].y - c[0].y + g * c[1].y)
        let bas = CGPoint(x: c[3].x - c[0].x + h * c[3].x, y: c[3].y - c[0].y + h * c[3].y)
        let place = { (p: CGPoint) -> CGPoint in
            let fuite: CGFloat = g * p.x + h * p.y + 1
            return CGPoint(x: (droite.x * p.x + bas.x * p.y + c[0].x) / fuite, y: (droite.y * p.x + bas.y * p.y + c[0].y) / fuite)
        }
        return Quadrilatere(place(q.hautGauche), place(q.hautDroite), place(q.basDroite), place(q.basGauche))
    }

    /// Bien plus sombre dehors que dedans : c'est l'écran qu'on voit autour, pas le reste de la feuille.
    private func entoureeDeNoir(_ image: CIImage) -> Bool {
        let n = 48, e = image.extent, petite = CGAffineTransform(scaleX: CGFloat(n) / e.width, y: CGFloat(n) / e.height).translatedBy(x: -e.minX, y: -e.minY)
        let cadre = CGRect(x: 0, y: 0, width: n, height: n)
        var points = [UInt8](repeating: 0, count: n * n)
        let vu = points.withUnsafeMutableBytes { place -> Bool in
            guard let vue = CIContext().createCGImage(image.transformed(by: petite), from: cadre),
                  let gris = CGContext(data: place.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            gris.draw(vue, in: cadre)
            return true
        }
        guard vu else { return false }
        var dedans = (somme: 0, n: 0), dehors = (somme: 0, n: 0)
        for (i, clair) in points.enumerated() {
            // La première ligne est celle du haut, comme nos coins.
            if couvre(CGPoint(x: (CGFloat(i % n) + 0.5) / CGFloat(n), y: (CGFloat(i / n) + 0.5) / CGFloat(n))) {
                dedans = (dedans.somme + Int(clair), dedans.n + 1)
            } else {
                dehors = (dehors.somme + Int(clair), dehors.n + 1)
            }
        }
        return dedans.n > 0 && dehors.n > 0 && dehors.somme * dedans.n * 10 < dedans.somme * dehors.n * 6
    }
}

/// Un mot, ou un bout de ligne, et sa place : entre 0 et 1, depuis le haut à gauche.
nonisolated struct Mot: Equatable, Sendable {
    var texte: String
    var cadre: CGRect

    /// `vite` : en un clin d'œil, assez pour savoir que c'est écrit, et souvent pour trouver le total.
    static func lire(_ image: VNImageRequestHandler, vite: Bool, connus: [String] = []) -> [Mot] {
        let demande = VNRecognizeTextRequest()
        demande.recognitionLevel = vite ? .fast : .accurate
        demande.recognitionLanguages = ["fr-FR"]
        // Les noms de fournisseurs et les montants ne sont pas des mots du dictionnaire.
        demande.usesLanguageCorrection = false
        demande.customWords = connus
        try? image.perform([demande])
        return (demande.results ?? []).compactMap { o in
            guard let t = o.topCandidates(1).first else { return nil }
            let c = o.boundingBox
            return Mot(texte: t.string, cadre: CGRect(x: c.minX, y: 1 - c.maxY, width: c.width, height: c.height))
        }
    }

    /// Une heure, une date, ou des icônes prises pour des lettres : rien qui vienne d'un papier.
    var horloge: Bool {
        texte.split(separator: " ").allSatisfy { m in
            m.count < 2 || m.wholeMatch(of: #/\d{1,2}:\d{2}|\d{1,2}/\d{1,2}/\d{2,4}/#) != nil
        }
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
}

/// Suit les papiers d'une image à l'autre : où ils sont, s'ils bougent encore, et si on sait ce que c'est.
nonisolated struct Guet: Sendable {
    private(set) var papiers: [Quadrilatere] = []
    /// Un montant s'y lit, ou le nom de ce que c'est. Faux : c'est peut-être un livre, ou un écran. Rien : il n'a pas encore lu.
    private(set) var reconnus: Bool?
    /// Combien d'images de suite ils n'ont pas bougé.
    private var calme = 0
    private var mots: [Mot] = []
    /// À quelle seconde il a cherché où c'est écrit, puis ce que c'est.
    private var vu = -9.0
    private var lu = -9.0
    private var essais = 0

    init() {}

    /// Trois images de suite au même endroit : c'est net.
    var nets: Int { calme >= 3 ? papiers.count : 0 }

    mutating func voir(_ image: VNImageRequestHandler, a seconde: Double, plusieurs: Bool) {
        let avant = papiers, formes = Quadrilatere.reperer(image, plusieurs: plusieurs)
        // Une fois qu'on le sait écrit, on le suit sans le relire. Un carnet posé à côté n'est relu que de temps en temps.
        let suivis = formes.filter { f in avant.contains { $0.proche(de: f, a: Self.pas) } }
        let perdu = avant.contains { a in !formes.contains { $0.proche(de: a, a: Self.pas) } }
        if suivis.count < formes.count, perdu || seconde - vu > 0.25 {
            mots = Mot.lire(image, vite: true)
            vu = seconde
        }
        papiers = formes.filter { suivis.contains($0) || $0.ecrit(mots) }

        // Un autre papier : il faudra le lire.
        if !Self.memes(papiers, avant, a: Self.pas) { reconnus = nil }
        guard Self.memes(papiers, avant, a: 0.025) else {
            calme = 0
            essais = 0
            // Il s'approche : ça se lira peut-être mieux.
            if reconnus == false { reconnus = nil }
            return
        }
        calme += 1
    }

    /// Net, il cherche ce que c'est. S'il n'a pas compris, il relit une seconde plus tard : la mise au point a pu se faire. Trois fois au plus.
    func doitLire(a seconde: Double) -> Bool {
        nets > 0 && reconnus != true && essais < 3 && seconde - lu > (essais == 0 ? 0.3 : 1)
    }

    mutating func lire(_ image: VNImageRequestHandler, a seconde: Double, connus: [String]) {
        essais += 1
        lu = seconde
        reconnus = papiers.contains(where: \.debout)
            && (comprend(Mot.lire(image, vite: true, connus: connus), connus) || comprend(Mot.lire(image, vite: false, connus: connus), connus))
    }

    private func comprend(_ mots: [Mot], _ connus: [String]) -> Bool {
        papiers.contains { $0.debout && Lecture(lignes: Mot.lignes($0.siens(mots)), connus: connus).reconnue }
    }

    /// Ce qu'un papier parcourt au plus entre deux images. Au-delà, c'en est un autre.
    private static let pas: CGFloat = 0.08

    private static func memes(_ a: [Quadrilatere], _ b: [Quadrilatere], a marge: CGFloat) -> Bool {
        !a.isEmpty && a.count == b.count && a.allSatisfy { q in b.contains { $0.proche(de: q, a: marge) } }
    }
}
