import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import Vision

// Ce que voit l'appareil photo, et ce qu'il prend pour un papier. Les scènes sont dessinées ; les images du Mac servent de décor.
let large = 1080, haut = 1440
let ci = CIContext()
let sortie = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "scenes"
try? FileManager.default.createDirectory(atPath: sortie, withIntermediateDirectories: true)

// MARK: Dessiner

func toile(_ w: Int, _ h: Int, _ dessiner: (CGContext) -> Void) -> CGImage {
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x: 0, y: CGFloat(h))
    c.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    dessiner(c)
    NSGraphicsContext.restoreGraphicsState()
    return c.makeImage()!
}

func ecrire(_ s: String, _ x: CGFloat, _ y: CGFloat, _ taille: CGFloat, gras: Bool = false, blanc: CGFloat = 0.12, droite: Bool = false, milieu: Bool = false) {
    let f = gras ? NSFont.boldSystemFont(ofSize: taille) : NSFont.systemFont(ofSize: taille)
    let a = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: NSColor(white: blanc, alpha: 1)])
    let l = a.size().width
    a.draw(at: NSPoint(x: droite ? x - l : milieu ? x - l / 2 : x, y: y))
}

func remplir(_ c: CGContext, _ r: CGRect, _ couleur: NSColor, rayon: CGFloat = 0) {
    c.setFillColor(couleur.cgColor)
    c.addPath(CGPath(roundedRect: r, cornerWidth: rayon, cornerHeight: rayon, transform: nil))
    c.fillPath()
}

let gris = { (b: CGFloat) in NSColor(white: b, alpha: 1) }

/// Un ticket de 80 mm, à dix points par millimètre.
func ticket(lignes n: Int = 9) -> CGImage {
    let h = 700 + n * 60
    return toile(800, h) { c in
        remplir(c, CGRect(x: 0, y: 0, width: 800, height: h), gris(0.97))
        ecrire("LE VERGER", 400, 60, 64, gras: true, milieu: true)
        ecrire("12 rue des Lilas", 400, 145, 30, milieu: true)
        ecrire("19/12/2026  18:42", 400, 190, 30, milieu: true)
        let quoi = ["Tomates", "Citrons", "Huile d'olive", "Farine", "Basilic", "Pommes", "Beurre doux", "Sel fin", "Levure"]
        for i in 0..<n {
            ecrire("\(i % 3 + 1) x \(quoi[i % quoi.count])", 60, 270 + CGFloat(i) * 60, 34)
            ecrire("\(i + 3),\(i)0", 740, 270 + CGFloat(i) * 60, 34, droite: true)
        }
        let y = 300 + CGFloat(n) * 60
        ecrire("TOTAL TTC", 60, y, 46, gras: true)
        ecrire("64,80 €", 740, y, 46, gras: true, droite: true)
        ecrire("Dont TVA 5,5 %", 60, y + 80, 30)
        ecrire("3,38", 740, y + 80, 30, droite: true)
        ecrire("Carte bancaire", 60, y + 130, 30)
        ecrire("Merci et à bientôt", 400, y + 230, 32, milieu: true)
    }
}

/// Une facture A4 : beaucoup de petites lignes.
func facture(paysage: Bool = false) -> CGImage {
    let w = paysage ? 2970 : 2100, h = paysage ? 2100 : 2970
    return toile(w, h) { c in
        let d = CGFloat(w) - 160
        remplir(c, CGRect(x: 0, y: 0, width: w, height: h), gris(0.98))
        ecrire("Primeurs Lacroix", 160, 150, 86, gras: true)
        ecrire("4 place du Marché, 75000 Paris", 160, 260, 36)
        ecrire("FACTURE", d, 150, 70, gras: true, droite: true)
        ecrire("N° 2026-1204", d, 240, 38, droite: true)
        ecrire("4 décembre 2026", d, 290, 38, droite: true)
        ecrire("Pizza Soleil", 160, 460, 44, gras: true)
        ecrire("8 avenue du Port", 160, 520, 38)
        remplir(c, CGRect(x: 160, y: 700, width: d - 160, height: 70), gris(0.88))
        ecrire("Désignation", 180, 712, 36, gras: true)
        ecrire("Montant", d - 20, 712, 36, gras: true, droite: true)
        for i in 0..<(paysage ? 10 : 16) {
            ecrire("Cagette de légumes de saison, livraison du matin, lot \(i + 1)", 180, 800 + CGFloat(i) * 70, 36)
            ecrire("\(i + 8),40", d - 20, 800 + CGFloat(i) * 70, 36, droite: true)
        }
        let y = CGFloat(h) - 700
        ecrire("Total HT", d - 420, y, 38)
        ecrire("203,41 €", d - 20, y, 38, droite: true)
        ecrire("TVA 5,5 %", d - 420, y + 60, 38)
        ecrire("11,19 €", d - 20, y + 60, 38, droite: true)
        ecrire("Total TTC", d - 420, y + 130, 48, gras: true)
        ecrire("214,60 €", d - 20, y + 130, 48, gras: true, droite: true)
        ecrire("Règlement par carte. Pénalités de retard selon la loi.", 160, CGFloat(h) - 240, 28, blanc: 0.4)
    }
}

/// Le petit ticket de la carte.
func ticketCarte() -> CGImage {
    toile(570, 800) { c in
        remplir(c, CGRect(x: 0, y: 0, width: 570, height: 800), gris(0.96))
        ecrire("CARTE BANCAIRE", 285, 60, 42, gras: true, milieu: true)
        ecrire("SANS CONTACT", 285, 120, 32, milieu: true)
        ecrire("le 08/07/26 à 14:12", 285, 200, 30, milieu: true)
        ecrire("FROID EXPRESS", 285, 250, 34, milieu: true)
        ecrire("MONTANT", 60, 380, 34)
        ecrire("240,00 EUR", 510, 380, 40, gras: true, droite: true)
        ecrire("DEBIT", 285, 480, 34, milieu: true)
        ecrire("TICKET CLIENT", 285, 580, 32, milieu: true)
        ecrire("A CONSERVER", 285, 630, 32, milieu: true)
    }
}

func livre() -> CGImage {
    toile(1300, 2000) { c in
        remplir(c, CGRect(x: 0, y: 0, width: 1300, height: 2000), gris(0.95))
        ecrire("Chapitre premier", 650, 160, 60, gras: true, milieu: true)
        for i in 0..<30 { ecrire("Le jardin dormait encore sous la brume quand elle ouvrit la porte et", 130, 320 + CGFloat(i) * 50, 32) }
        ecrire("12", 650, 1880, 30, milieu: true)
    }
}

func unie(_ w: Int, _ h: Int, _ couleur: NSColor, rayon: CGFloat = 0) -> CGImage {
    toile(w, h) { c in remplir(c, CGRect(x: 0, y: 0, width: w, height: h), couleur, rayon: rayon) }
}

func clavier() -> CGImage {
    toile(2800, 1150) { c in
        remplir(c, CGRect(x: 0, y: 0, width: 2800, height: 1150), gris(0.82), rayon: 60)
        let rangs = ["&é\"'(-è_çà)=", "AZERTYUIOP^$", "QSDFGHJKLMù*", "WXCVBN,;:!<>"]
        for (j, r) in rangs.enumerated() {
            for (i, l) in r.enumerated() {
                let x = 80 + CGFloat(j) * 40 + CGFloat(i) * 210, y = 80 + CGFloat(j) * 210
                remplir(c, CGRect(x: x, y: y, width: 190, height: 190), gris(0.16), rayon: 24)
                ecrire(String(l), x + 95, y + 55, 64, blanc: 0.95, milieu: true)
            }
        }
        remplir(c, CGRect(x: 700, y: 920, width: 1300, height: 170), gris(0.16), rayon: 24)
    }
}

/// Un écran d'ordinateur, avec une page ouverte dessus.
func ecran() -> CGImage {
    toile(3200, 1900) { c in
        remplir(c, CGRect(x: 0, y: 0, width: 3200, height: 1900), gris(0.08), rayon: 40)
        remplir(c, CGRect(x: 60, y: 60, width: 3080, height: 1700), NSColor(red: 0.2, green: 0.35, blue: 0.6, alpha: 1))
        remplir(c, CGRect(x: 300, y: 160, width: 2300, height: 1450), gris(1), rayon: 24)
        ecrire("Boîte de réception", 380, 230, 60, gras: true)
        for i in 0..<14 {
            ecrire("Réunion de jeudi, le compte rendu est en pièce jointe", 380, 360 + CGFloat(i) * 82, 44)
            ecrire("\(i + 8):15", 2500, 360 + CGFloat(i) * 82, 44, droite: true)
        }
    }
}

func portable() -> CGImage {
    toile(2800, 3900) { c in
        c.draw(ecran(), in: CGRect(x: 0, y: 0, width: 2800, height: 1660))
        remplir(c, CGRect(x: 0, y: 1700, width: 2800, height: 2100), gris(0.72), rayon: 60)
        c.draw(clavier(), in: CGRect(x: 120, y: 1800, width: 2560, height: 1050))
        remplir(c, CGRect(x: 850, y: 2950, width: 1100, height: 720), gris(0.66), rayon: 40)
    }
}

// MARK: Les tables

func bois(_ clair: CGFloat = 0.45) -> CIImage {
    CIImage(cgImage: toile(large, haut) { c in
        remplir(c, CGRect(x: 0, y: 0, width: large, height: haut), NSColor(red: clair, green: clair * 0.72, blue: clair * 0.5, alpha: 1))
        var g = SystemRandomNumberGenerator()
        for _ in 0..<700 {
            let y = CGFloat.random(in: 0..<CGFloat(haut), using: &g), v = CGFloat.random(in: -0.08...0.08, using: &g)
            c.setFillColor(NSColor(red: clair + v, green: (clair + v) * 0.72, blue: (clair + v) * 0.5, alpha: 0.5).cgColor)
            c.fill(CGRect(x: CGFloat.random(in: -200..<900, using: &g), y: y, width: CGFloat.random(in: 200..<900, using: &g), height: CGFloat.random(in: 1..<5, using: &g)))
        }
    })
}

func claire() -> CIImage { CIImage(cgImage: unie(large, haut, gris(0.86))) }

func carrelage() -> CIImage {
    CIImage(cgImage: toile(large, haut) { c in
        remplir(c, CGRect(x: 0, y: 0, width: large, height: haut), gris(0.55))
        for j in 0..<5 { for i in 0..<4 { remplir(c, CGRect(x: i * 300 - 40, y: j * 300 - 30, width: 288, height: 288), gris(0.8 + CGFloat((i + j) % 3) * 0.03)) } }
    })
}

/// Posé à plat, un peu de travers, un peu plus loin en haut qu'en bas.
func poser(_ papier: CGImage, _ fond: CIImage, _ x: CGFloat, _ y: CGFloat, largeur w: CGFloat, degres: CGFloat = 3) -> CIImage {
    let h = w * CGFloat(papier.height) / CGFloat(papier.width), a = degres * .pi / 180
    let coins = [CGPoint(x: -w * 0.485, y: -h / 2), CGPoint(x: w * 0.485, y: -h / 2), CGPoint(x: w / 2, y: h / 2), CGPoint(x: -w / 2, y: h / 2)].map { p in
        CGPoint(x: x + p.x * cos(a) - p.y * sin(a), y: CGFloat(haut) - (y + p.x * sin(a) + p.y * cos(a)))
    }
    let f = CIFilter.perspectiveTransform()
    f.inputImage = CIImage(cgImage: papier)
    f.topLeft = coins[0]
    f.topRight = coins[1]
    f.bottomRight = coins[2]
    f.bottomLeft = coins[3]
    let pose = f.outputImage!, rien = CIVector(x: 0, y: 0, z: 0, w: 0)
    let ombre = pose.applyingFilter("CIColorMatrix", parameters: ["inputRVector": rien, "inputGVector": rien, "inputBVector": rien, "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.5)])
        .transformed(by: CGAffineTransform(translationX: 5, y: -8)).applyingGaussianBlur(sigma: 8)
    return pose.composited(over: ombre.composited(over: fond))
}

/// Comme une image de l'appareil : pas tout à fait nette, et compressée.
func finir(_ i: CIImage) -> CGImage {
    let r = CGRect(x: 0, y: 0, width: large, height: haut)
    let douce = i.clampedToExtent().applyingGaussianBlur(sigma: 0.8).cropped(to: r)
    return ci.createCGImage(douce, from: r)!
}

func garder(_ i: CGImage, _ nom: String) {
    let petit = CIImage(cgImage: i).transformed(by: CGAffineTransform(scaleX: 0.5, y: 0.5))
    try? ci.jpegRepresentation(of: petit, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)?.write(to: URL(fileURLWithPath: "\(sortie)/\(nom).jpg"))
}

// MARK: Regarder

struct Quad {
    var c: [CGPoint]
    init(_ o: VNRectangleObservation) { c = [o.topLeft, o.topRight, o.bottomRight, o.bottomLeft].map { CGPoint(x: $0.x, y: 1 - $0.y) } }
    var aire: CGFloat {
        var d: CGFloat = 0
        for i in 0..<4 { let a = c[i], b = c[(i + 1) % 4]; d += a.x * b.y - b.x * a.y }
        return abs(d) / 2
    }
    var centre: CGPoint { CGPoint(x: c.map(\.x).reduce(0, +) / 4, y: c.map(\.y).reduce(0, +) / 4) }
    /// La largeur du papier pour une hauteur de 1. L'image fait trois de large pour quatre de haut.
    var forme: CGFloat {
        let l = { (a: CGPoint, b: CGPoint) in hypot((a.x - b.x) * 3, (a.y - b.y) * 4) }
        return (l(c[0], c[1]) + l(c[3], c[2])) / max(0.001, l(c[0], c[3]) + l(c[1], c[2]))
    }
    func couvre(_ p: CGPoint) -> Bool {
        let s = (0..<4).map { i in let a = c[i], b = c[(i + 1) % 4]; return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) }
        return s.allSatisfy { $0 >= 0 } || s.allSatisfy { $0 <= 0 }
    }
}

func n(_ x: CGFloat) -> String { String(format: "%.2f", Double(x)) }
func duree(_ f: () -> Void) -> Int { let d = Date(); f(); return Int(Date().timeIntervalSince(d) * 1000) }

func regarder(_ nom: String, _ i: CGImage) {
    let entier = VNDetectDocumentSegmentationRequest(), autour = VNDetectRectanglesRequest(), texte = VNDetectTextRectanglesRequest()
    autour.maximumObservations = 6
    autour.minimumConfidence = 0.6
    autour.minimumAspectRatio = 0.2
    autour.minimumSize = 0.15
    let vite = VNRecognizeTextRequest(), bien = VNRecognizeTextRequest()
    vite.recognitionLevel = .fast
    bien.recognitionLevel = .accurate
    for r in [vite, bien] { r.recognitionLanguages = ["fr-FR"]; r.usesLanguageCorrection = false }
    let h = VNImageRequestHandler(cgImage: i)
    let t1 = duree { try? h.perform([entier]) }, t2 = duree { try? h.perform([autour]) }, t3 = duree { try? h.perform([texte]) }
    let t4 = duree { try? h.perform([vite]) }, t5 = duree { try? h.perform([bien]) }

    let mots = (texte.results ?? []).map { CGPoint(x: $0.boundingBox.midX, y: 1 - $0.boundingBox.midY) }
    let lus = { (r: VNRecognizeTextRequest) in (r.results ?? []).map { (CGPoint(x: $0.boundingBox.midX, y: 1 - $0.boundingBox.midY), $0.topCandidates(1).first?.string ?? "") } }
    let dit = { (q: Quad) in "aire \(n(q.aire)) forme \(n(q.forme)) zones \(mots.filter(q.couvre).count) vite \(lus(vite).filter { q.couvre($0.0) }.count) bien \(lus(bien).filter { q.couvre($0.0) }.count)" }

    let seg = entier.results ?? []
    let papier = seg.prefix(1).map(Quad.init).filter { $0.aire > 0.08 }
    let voisins = (autour.results ?? []).map(Quad.init).filter { v in papier.allSatisfy { !$0.couvre(v.centre) && !v.couvre($0.centre) } }
    print("\(nom) | avant : \(papier.count + voisins.count) papier(s) | ms \(t1) \(t2) \(t3) \(t4) \(t5) | zones \(mots.count) vite \(lus(vite).count) bien \(lus(bien).count)")
    for o in seg { print("     page   sur \(n(CGFloat(o.confidence))) \(dit(Quad(o)))") }
    for o in autour.results ?? [] { print("     cadre  sur \(n(CGFloat(o.confidence))) \(dit(Quad(o)))") }
    garder(i, nom.replacingOccurrences(of: " ", with: "-"))
}

// MARK: Les scènes

let t = ticket(), long = ticket(lignes: 26), a4 = facture(), carte = ticketCarte()
let papiers: [(String, CIImage)] = [
    ("oui ticket sur bois", poser(t, bois(), 540, 700, largeur: 520)),
    ("oui ticket de loin", poser(t, bois(), 600, 760, largeur: 320, degres: -8)),
    ("oui ticket long", poser(long, bois(0.35), 540, 720, largeur: 420)),
    ("oui facture A4", poser(a4, bois(), 540, 720, largeur: 880, degres: 2)),
    ("oui facture A4 table claire", poser(a4, claire(), 540, 720, largeur: 860, degres: -3)),
    ("oui facture A4 de loin", poser(a4, bois(0.3), 540, 760, largeur: 600, degres: 6)),
    ("oui ticket de carte", poser(carte, bois(), 540, 720, largeur: 430)),
    ("oui ticket table claire", poser(t, claire(), 540, 720, largeur: 500, degres: 5)),
    ("oui ticket sur carrelage", poser(t, carrelage(), 540, 700, largeur: 480)),
    ("oui deux tickets", poser(t, poser(carte, bois(), 800, 760, largeur: 330, degres: 4), 310, 700, largeur: 400, degres: -3)),
    ("oui facture en travers", poser(facture(paysage: true), bois(), 540, 720, largeur: 980, degres: 2)),
    ("peut-etre livre", poser(livre(), bois(), 540, 720, largeur: 760)),
    ("non table", bois()),
    ("non table claire", claire()),
    ("non carrelage", carrelage()),
    ("non feuille blanche", poser(unie(2100, 2970, gris(0.97)), bois(), 540, 720, largeur: 800)),
    ("non carnet", poser(unie(1480, 2100, NSColor(red: 0.15, green: 0.3, blue: 0.5, alpha: 1), rayon: 40), bois(), 540, 720, largeur: 640)),
    ("non telephone", poser(unie(720, 1480, gris(0.06), rayon: 90), bois(), 540, 720, largeur: 420)),
    ("non clavier", poser(clavier(), bois(), 540, 760, largeur: 1000, degres: 1)),
    ("non ecran", poser(ecran(), bois(0.6), 540, 640, largeur: 1040, degres: 0)),
    ("non portable", poser(portable(), bois(), 540, 720, largeur: 940, degres: 0)),
    ("non bureau", poser(unie(720, 1480, gris(0.06), rayon: 90), poser(clavier(), poser(unie(1480, 2100, NSColor(red: 0.6, green: 0.2, blue: 0.2, alpha: 1)), bois(), 250, 1050, largeur: 400, degres: 7), 540, 380, largeur: 960, degres: -2), 800, 1050, largeur: 260, degres: -5)),
]
for (nom, i) in papiers { regarder(nom, finir(i)) }

// Le décor du Mac : des paysages, des fleurs, des objets.
var images: [URL] = []
for dossier in ["/Library/User Pictures", "/System/Library/Desktop Pictures"] {
    guard let e = FileManager.default.enumerator(at: URL(fileURLWithPath: dossier), includingPropertiesForKeys: nil) else { continue }
    for case let u as URL in e where ["heic", "jpg", "jpeg", "png", "tif"].contains(u.pathExtension.lowercased()) { images.append(u) }
}
print("images du Mac : \(images.count)")
let pas = max(1, images.count / 40)
for (k, u) in images.enumerated() where k % pas == 0 {
    guard let i = CIImage(contentsOf: u), i.extent.width > 100 else { continue }
    let e = max(CGFloat(large) / i.extent.width, CGFloat(haut) / i.extent.height)
    let grande = i.transformed(by: CGAffineTransform(scaleX: e, y: e))
    let centree = grande.transformed(by: CGAffineTransform(translationX: CGFloat(large) / 2 - grande.extent.midX, y: CGFloat(haut) / 2 - grande.extent.midY))
    regarder("mac \(k) \(u.deletingPathExtension().lastPathComponent)", finir(centree))
}
