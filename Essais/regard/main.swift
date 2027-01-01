import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import Vision

// Montre des scènes dessinées au vrai code de l'application (Guet.swift), et vérifie ce qu'il prend pour un papier. S'arrête en erreur si une scène n'est pas jugée comme prévu.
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
    let haute: CGFloat = w * 0.485, basse: CGFloat = w / 2, moitie: CGFloat = h / 2, c: CGFloat = cos(a), s: CGFloat = sin(a)
    let plats: [CGPoint] = [CGPoint(x: -haute, y: -moitie), CGPoint(x: haute, y: -moitie), CGPoint(x: basse, y: moitie), CGPoint(x: -basse, y: moitie)]
    let coins: [CGPoint] = plats.map { (p: CGPoint) -> CGPoint in
        let dx: CGFloat = p.x * c - p.y * s, dy: CGFloat = p.x * s + p.y * c
        return CGPoint(x: x + dx, y: CGFloat(haut) - y - dy)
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

func duree(_ f: () -> Void) -> Int { let d = Date(); f(); return Int(Date().timeIntervalSince(d) * 1000) }
func dit(_ b: Bool?) -> String { b.map { $0 ? "oui" : "non" } ?? "pas lu" }

/// Le guet, comme sur l'iPhone : dix images par seconde.
struct Film {
    var guet = Guet()
    var seconde = 100.0
    var voir: [Int] = [], lire: [Int] = []

    mutating func montrer(_ i: CGImage, _ fois: Int = 1) {
        for _ in 0..<fois {
            seconde += 0.1
            let h = VNImageRequestHandler(cgImage: i), t = seconde
            voir.append(duree { guet.voir(h, a: t, plusieurs: true) })
            if guet.doitLire(a: t) { lire.append(duree { guet.lire(h, a: t, connus: ["Primeurs Lacroix", "Froid Express"]) }) }
        }
    }
}

var fautes = 0

/// `papiers` : combien il doit en voir. `connus` : doit-il partir tout seul ? `coupes` : combien il en découpe sur la photo.
/// Pour chaque papier vu, combien de lignes dépassent de son bord.
func depassent(_ image: CIImage) -> String {
    let h = VNImageRequestHandler(ciImage: image), mots = Mot.lire(h, vite: true)
    return Quadrilatere.reperer(h, plusieurs: true).map { String($0.depassent(mots)) }.joined(separator: " ")
}

func regarder(_ nom: String, _ image: CIImage, papiers: Int, connus: Bool? = nil, coupes: Int? = nil) {
    let i = finir(image)
    var f = Film()
    f.montrer(i, 4)
    let tot = f.guet.reconnus
    // Un peu plus tard, il a relu.
    f.montrer(i, 22)
    let n = f.guet.nets, su = f.guet.reconnus, c = Quadrilatere.chercher(CIImage(cgImage: i), plusieurs: true)
    let bon = n == papiers && (connus == nil || su == connus) && (coupes == nil || c.count == coupes)
    if !bon { fautes += 1 }
    print("\(bon ? "bon  " : "FAUX ") \(nom) : voit \(n), reconnu \(dit(tot)) puis \(dit(su)), découpe \(c.count), dépassent \(depassent(CIImage(cgImage: i))) | voir \(f.voir.prefix(4).map(String.init).joined(separator: " ")) lire \(f.lire.map(String.init).joined(separator: " ")) ms")
    garder(i, nom.replacingOccurrences(of: " ", with: "-"))
}

func suivre(_ nom: String, _ etapes: [(String, CIImage, Int, Int, Bool?)]) {
    var f = Film()
    for (quoi, image, fois, nets, su) in etapes {
        let avant = f.lire.count
        f.montrer(finir(image), fois)
        let bon = f.guet.nets == nets && f.guet.reconnus == su
        if !bon { fautes += 1 }
        print("\(bon ? "bon  " : "FAUX ") \(nom), \(quoi) : voit \(f.guet.nets), reconnu \(dit(f.guet.reconnus)), a lu \(f.lire.count - avant) fois")
    }
}

// MARK: Une page sur un écran d'ordinateur

/// L'écran : le noir de la visionneuse, une page ou deux, et parfois la barre du bas avec l'heure, ou un mot à côté. Les pages se placent depuis le haut à gauche.
func visionneuse(_ pages: [(CGImage, CGRect)], _ w: Int = 2400, _ h: Int = 1900, barre: Bool = false, mot: String? = nil) -> CGImage {
    toile(w, h) { c in
        let lw = CGFloat(w), lh = CGFloat(h)
        remplir(c, CGRect(x: 0, y: 0, width: w, height: h), gris(0.12))
        for (page, place) in pages {
            // `draw` met le haut de l'image en bas quand la toile compte depuis le haut.
            c.saveGState()
            c.translateBy(x: place.minX, y: place.maxY)
            c.scaleBy(x: 1, y: -1)
            c.draw(page, in: CGRect(x: 0, y: 0, width: place.width, height: place.height))
            c.restoreGState()
        }
        if let mot { ecrire(mot, lw * 0.11, lh * 0.5, 40, blanc: 0.92) }
        if barre {
            remplir(c, CGRect(x: 0, y: lh - 60, width: lw, height: 60), gris(0.86))
            ecrire("17:45", lw - 40, lh - 56, 22, droite: true)
            ecrire("01/01/2027", lw - 40, lh - 30, 22, droite: true)
        }
    }
}

let photoLarge = 2160, photoHaute = 2880

/// Un plan pris en photo de biais, comme le voit vraiment un objectif : c'est ce qui permet de retrouver la forme d'une page. `part` : la largeur qu'il prend dans la photo.
func prendre(_ plan: CGImage, penche: CGFloat = 0, tourne: CGFloat = 0, roule: CGFloat = 0, part: CGFloat = 1.25, rayures: Bool = true) -> CGImage {
    let lw = CGFloat(plan.width), lh = CGFloat(plan.height), foyer: CGFloat = 2260, r = CGFloat.pi / 180
    let loin: CGFloat = foyer * lw / (part * CGFloat(photoLarge))
    let (cp, sp) = (cos(penche * r), sin(penche * r)), (ct, st) = (cos(tourne * r), sin(tourne * r)), (cr, sr) = (cos(roule * r), sin(roule * r))
    func voir(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        let x1: CGFloat = x * cr - y * sr, y1: CGFloat = x * sr + y * cr
        let y2: CGFloat = y1 * cp, z2: CGFloat = y1 * sp
        let x3: CGFloat = x1 * ct + z2 * st, z3: CGFloat = z2 * ct - x1 * st
        let d: CGFloat = loin + z3
        return CGPoint(x: foyer * x3 / d + CGFloat(photoLarge) / 2, y: foyer * y2 / d + CGFloat(photoHaute) / 2)
    }
    let f = CIFilter.perspectiveTransform()
    f.inputImage = CIImage(cgImage: plan)
    f.topLeft = voir(-lw / 2, lh / 2)
    f.topRight = voir(lw / 2, lh / 2)
    f.bottomRight = voir(lw / 2, -lh / 2)
    f.bottomLeft = voir(-lw / 2, -lh / 2)
    let cadre = CGRect(x: 0, y: 0, width: photoLarge, height: photoHaute)
    var i = f.outputImage!.composited(over: CIImage(color: CIColor(red: 0.2, green: 0.19, blue: 0.18)).cropped(to: cadre))
    if rayures {
        // Les rayures colorées d'un écran pris en photo.
        let b = CIFilter.stripesGenerator()
        b.color0 = CIColor(red: 1, green: 0.7, blue: 0.8, alpha: 0.14)
        b.color1 = CIColor(red: 0.7, green: 1, blue: 0.9, alpha: 0.14)
        b.width = 31
        b.sharpness = 0.2
        i = b.outputImage!.transformed(by: CGAffineTransform(rotationAngle: 0.5)).cropped(to: cadre).composited(over: i)
    }
    return ci.createCGImage(i.clampedToExtent().applyingGaussianBlur(sigma: 1).cropped(to: cadre), from: cadre)!
}

/// La part de l'image qui est noire.
func noir(_ i: CIImage) -> Double {
    let n = 100, e = i.extent, cadre = CGRect(x: 0, y: 0, width: n, height: n)
    let petite = i.transformed(by: CGAffineTransform(scaleX: CGFloat(n) / e.width, y: CGFloat(n) / e.height).translatedBy(x: -e.minX, y: -e.minY))
    var points = [UInt8](repeating: 0, count: n * n)
    points.withUnsafeMutableBytes { place in
        let c = CGContext(data: place.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        c.draw(ci.createCGImage(petite, from: cadre)!, in: cadre)
    }
    return Double(points.count { $0 < 90 }) / Double(n * n)
}

/// `premier` : où la première recherche a cru voir le papier, quand on veut qu'elle se trompe. `garde` : ce qui doit encore se lire à la fin. `page` : une page A4 seule doit en sortir, à sa forme.
func decouper(_ nom: String, _ photo: CGImage, premier: [CGPoint]? = nil, garde: [String], page: Bool, attendues: [Double] = []) {
    let image = CIImage(cgImage: photo)
    let trouves = premier.map { [Quadrilatere($0[0], $0[1], $0[2], $0[3])] } ?? Quadrilatere.chercher(image, plusieurs: true)
    var droits: [CIImage] = []
    let ms = duree { droits = trouves.isEmpty ? [image] : trouves.map { $0.decouper(image) } }
    let avant = trouves.map { $0.redresser(image) }
    let lus = droits.map { d in Mot.lire(VNImageRequestHandler(ciImage: d), vite: false).map(\.texte).joined(separator: " ") }.joined(separator: " ").replacingOccurrences(of: " ", with: "")
    let perdus = garde.filter { !lus.contains($0.replacingOccurrences(of: " ", with: "")) }
    let formes = droits.map { Double($0.extent.height / $0.extent.width) }, noirs = droits.map(noir)
    let bon = perdus.isEmpty && (!page || (droits.count == 1 && noirs[0] < 0.06 && formes[0] > 1.27 && formes[0] < 1.65))
        && (attendues.isEmpty || (attendues.count == formes.count && zip(attendues, formes).allSatisfy { abs($0 - $1) < 0.15 * $0 }))
    if !bon { fautes += 1 }
    let dit = { (v: [Double], f: String) in v.map { String(format: f, $0) }.joined(separator: " ") }
    print("\(bon ? "bon  " : "FAUX ") \(nom) : \(droits.count) image(s), forme \(dit(avant.map { Double($0.extent.height / $0.extent.width) }, "%.2f")) puis \(dit(formes, "%.2f")), noir \(dit(avant.map(noir), "%.2f")) puis \(dit(noirs, "%.2f")), dépassent \(depassent(image))\(perdus.isEmpty ? "" : ", PERDU : " + perdus.joined(separator: ", ")), \(ms) ms")
    garder(photo, "photo-" + nom.replacingOccurrences(of: " ", with: "-"))
    for (n, d) in droits.enumerated() { garder(ci.createCGImage(d, from: d.extent)!, "decoupe-" + nom.replacingOccurrences(of: " ", with: "-") + "-\(n + 1)") }
}

// MARK: Les scènes

let t = ticket(), long = ticket(lignes: 26), a4 = facture(), carte = ticketCarte()
let carnet = unie(1480, 2100, NSColor(red: 0.15, green: 0.3, blue: 0.5, alpha: 1), rayon: 40), telephone = unie(720, 1480, gris(0.06), rayon: 90)
let c = { (x: CGFloat, y: CGFloat) in CGPoint(x: x, y: y) }
let partie = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "tout"

func pagesSurUnEcran() {
    let feuille = CGRect(x: 620, y: 40, width: 1160, height: 1640), dedans = ["214,60", "203,41", "Primeurs Lacroix"]
    let seule = visionneuse([(a4, feuille)]), barre = visionneuse([(a4, feuille)], 2400, 1760, barre: true), mot = visionneuse([(a4, feuille)], mot: "Solde 812,35")
    let suite = visionneuse([(a4, CGRect(x: 620, y: -820, width: 1160, height: 1640)), (t, CGRect(x: 820, y: 860, width: 640, height: 992))])
    decouper("page de face", prendre(seule), garde: dedans, page: true)
    decouper("page de biais", prendre(seule, penche: 10, tourne: 18, roule: 3), garde: dedans, page: true)
    decouper("page vue d en bas", prendre(seule, penche: -22), garde: dedans, page: true)
    decouper("page et horloge", prendre(barre, penche: 12, tourne: -10), garde: dedans, page: true)
    // La première recherche a pris tout l'écran, et de travers.
    decouper("tout l ecran, de face", prendre(seule), premier: [c(0.02, 0.12), c(0.98, 0.09), c(0.97, 0.9), c(0.03, 0.93)], garde: dedans, page: true)
    decouper("tout l ecran, de biais", prendre(seule, penche: 10, tourne: 18, roule: 3), premier: [c(0.01, 0.1), c(0.99, 0.13), c(0.98, 0.93), c(0.02, 0.88)], garde: dedans, page: true)
    decouper("tout l ecran, d en bas", prendre(seule, penche: -22), premier: [c(0.01, 0.1), c(0.99, 0.08), c(0.97, 0.94), c(0.03, 0.92)], garde: dedans, page: true)
    decouper("tout l ecran et l horloge", prendre(barre, penche: 12, tourne: -10), premier: [c(0.01, 0.1), c(0.99, 0.12), c(0.98, 0.95), c(0.02, 0.9)], garde: dedans, page: true)
    // Autre chose à lire à côté : rien ne se perd.
    decouper("deux pages qui se suivent", prendre(suite, penche: 8), garde: ["214,60", "64,80"], page: false)
    decouper("deux pages, tout l ecran", prendre(suite, penche: 8), premier: [c(0.01, 0.08), c(0.99, 0.08), c(0.97, 0.94), c(0.03, 0.94)], garde: ["214,60", "64,80"], page: false)
    decouper("un mot a cote", prendre(mot, tourne: 10), premier: [c(0.01, 0.08), c(0.99, 0.08), c(0.97, 0.94), c(0.03, 0.94)], garde: ["214,60", "812,35"], page: false)
    // De vrais papiers, sur une table sombre.
    let nuit = unie(2400, 3200, gris(0.1))
    func table(_ papiers: [(CGImage, CGRect)]) -> CGImage {
        toile(2400, 3200) { x in
            x.draw(nuit, in: CGRect(x: 0, y: 0, width: 2400, height: 3200))
            for (p, r) in papiers {
                x.saveGState()
                x.translateBy(x: r.minX, y: r.maxY)
                x.scaleBy(x: 1, y: -1)
                x.draw(p, in: CGRect(x: 0, y: 0, width: r.width, height: r.height))
                x.restoreGState()
            }
        }
    }
    decouper("facture sur table noire", prendre(table([(a4, CGRect(x: 420, y: 500, width: 1560, height: 2206))]), penche: 14, tourne: 6, part: 1, rayures: false), garde: dedans, page: true)
    decouper("deux tickets sur table noire", prendre(table([(t, CGRect(x: 240, y: 600, width: 900, height: 1395)), (carte, CGRect(x: 1360, y: 900, width: 760, height: 1066))]), penche: 10, part: 1, rayures: false), garde: ["Tomates", "64,80", "240,00"], page: false, attendues: [1.55, 1.41])
    // Une facture posée sur une autre : elle seule.
    let pile = toile(2400, 3200) { x in
        remplir(x, CGRect(x: 0, y: 0, width: 2400, height: 3200), gris(0.4))
        for (tour, cx, cy) in [(CGFloat(11), CGFloat(1380), CGFloat(1420)), (CGFloat(-2), CGFloat(1080), CGFloat(1700))] {
            x.saveGState()
            x.translateBy(x: cx, y: cy)
            x.rotate(by: tour * .pi / 180)
            x.setShadow(offset: .zero, blur: 40, color: CGColor(gray: 0, alpha: 0.8))
            x.scaleBy(x: 1, y: -1)
            x.draw(a4, in: CGRect(x: -700, y: -990, width: 1400, height: 1980))
            x.restoreGState()
        }
    }
    decouper("une facture sur une autre", prendre(pile, penche: 8, part: 1, rayures: false), garde: dedans, page: true)
    // De si près que ses bords ne se voient plus.
    decouper("facture de tout pres", prendre(table([(a4, CGRect(x: -60, y: -60, width: 2520, height: 3564))]), penche: 4, tourne: 3, part: 1.02, rayures: false), garde: ["Primeurs Lacroix", "23,40"], page: false)
    decouper("deux tickets, un seul contour", prendre(table([(t, CGRect(x: 640, y: 300, width: 900, height: 1395)), (carte, CGRect(x: 720, y: 1760, width: 760, height: 1066))]), penche: 10, part: 1, rayures: false),
             premier: [c(0.15, 0.08), c(0.85, 0.08), c(0.85, 0.94), c(0.15, 0.94)], garde: ["64,80", "240,00"], page: false)
}

if partie != "guet" { pagesSurUnEcran() }
if partie != "ecran" {

    regarder("ticket sur bois", poser(t, bois(), 540, 700, largeur: 520), papiers: 1, connus: true, coupes: 1)
    regarder("ticket de loin", poser(t, bois(), 600, 760, largeur: 320, degres: -8), papiers: 1, connus: true, coupes: 1)
    regarder("ticket long", poser(long, bois(0.35), 540, 720, largeur: 420), papiers: 1, connus: true, coupes: 1)
    regarder("facture A4", poser(a4, bois(), 540, 720, largeur: 880, degres: 2), papiers: 1, connus: true, coupes: 1)
    regarder("facture A4 table claire", poser(a4, claire(), 540, 720, largeur: 860, degres: -3), papiers: 1, connus: true, coupes: 1)
    regarder("facture A4 de loin", poser(a4, bois(0.3), 540, 760, largeur: 600, degres: 6), papiers: 1, connus: true, coupes: 1)
    regarder("ticket de carte", poser(carte, bois(), 540, 720, largeur: 430), papiers: 1, connus: true, coupes: 1)
    regarder("ticket table claire", poser(t, claire(), 540, 720, largeur: 500, degres: 5), papiers: 1, connus: true, coupes: 1)
    regarder("ticket sur carrelage", poser(t, carrelage(), 540, 700, largeur: 480), papiers: 1, connus: true, coupes: 1)
    regarder("deux tickets", poser(t, poser(carte, bois(), 800, 760, largeur: 330, degres: 4), 310, 700, largeur: 400, degres: -3), papiers: 2, connus: true, coupes: 2)
    regarder("ticket a cote d'un carnet", poser(t, poser(carnet, bois(), 830, 740, largeur: 400, degres: 3), 300, 700, largeur: 420, degres: -2), papiers: 1, connus: true, coupes: 1)
    regarder("ticket sur un bureau", poser(t, poser(telephone, poser(clavier(), bois(), 540, 280, largeur: 960, degres: -2), 860, 980, largeur: 250, degres: -5), 340, 920, largeur: 440, degres: 3), papiers: 1, connus: true, coupes: 1)
    regarder("ticket pas net", poser(t, bois(), 540, 700, largeur: 520).clampedToExtent().applyingGaussianBlur(sigma: 2.5), papiers: 1, connus: true, coupes: 1)
    // Couché : il le voit, et attend qu'on appuie.
    regarder("facture en travers", poser(facture(paysage: true), bois(), 540, 720, largeur: 980, degres: 2), papiers: 1, connus: false, coupes: 1)
    regarder("livre", poser(livre(), bois(), 540, 720, largeur: 760), papiers: 1, connus: false, coupes: 1)
    regarder("ecran", poser(ecran(), bois(0.6), 540, 640, largeur: 1040, degres: 0), papiers: 1, connus: false)
    regarder("table", bois(), papiers: 0, coupes: 0)
    regarder("table claire", claire(), papiers: 0)
    regarder("carrelage", carrelage(), papiers: 0, coupes: 0)
    regarder("feuille blanche", poser(unie(2100, 2970, gris(0.97)), bois(), 540, 720, largeur: 800), papiers: 0, coupes: 1)
    regarder("carnet", poser(carnet, bois(), 540, 720, largeur: 640), papiers: 0)
    regarder("telephone", poser(telephone, bois(), 540, 720, largeur: 420), papiers: 0)
    regarder("clavier", poser(clavier(), bois(), 540, 760, largeur: 1000, degres: 1), papiers: 0)
    regarder("bureau", poser(telephone, poser(clavier(), poser(unie(1480, 2100, NSColor(red: 0.6, green: 0.2, blue: 0.2, alpha: 1)), bois(), 250, 1050, largeur: 400, degres: 7), 540, 380, largeur: 960, degres: -2), 800, 1050, largeur: 260, degres: -5), papiers: 0)
    // L'ordinateur ouvert : ni l'un ni l'autre ne part tout seul.
    do {
        var f = Film()
        f.montrer(finir(poser(portable(), bois(), 540, 720, largeur: 940, degres: 0)), 26)
        let bon = f.guet.reconnus != true
        if !bon { fautes += 1 }
        print("\(bon ? "bon  " : "FAUX ") portable : voit \(f.guet.nets), reconnu \(dit(f.guet.reconnus))")
    }

    let table = bois()
    suivre("deux papiers l'un apres l'autre", [
        ("le premier", poser(t, table, 540, 700, largeur: 520), 5, 1, true),
        ("la table vide", table, 6, 0, nil),
        ("le second", poser(a4, table, 540, 720, largeur: 800), 5, 1, true),
    ])
    suivre("il remplace l'un par l'autre", [
        ("le premier", poser(t, table, 420, 640, largeur: 420), 5, 1, true),
        ("le livre", poser(livre(), table, 560, 760, largeur: 760), 5, 1, false),
    ])
    suivre("la main bouge", [
        ("immobile", poser(t, table, 500, 700, largeur: 520), 5, 1, true),
        ("un peu", poser(t, table, 545, 700, largeur: 520), 1, 0, true),
        ("encore un peu", poser(t, table, 590, 700, largeur: 520), 1, 0, true),
        ("de nouveau immobile", poser(t, table, 590, 700, largeur: 520), 3, 1, true),
    ])
}
print(fautes == 0 ? "Tout est jugé comme prévu." : "\(fautes) scène(s) à revoir.")
exit(fautes == 0 ? 0 : 1)
