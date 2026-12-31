import Noyau
import SwiftUI

// Les dessins des cartes : ce qu'on cherche se reconnaît avant d'être lu.

/// Le papier d'un fournisseur, à son nom, avec sa date et son montant.
struct DessinPapier: View {
    private let nature: Nature
    private let nom: String
    private let jour: Jour?
    private let montant: Montant?
    private let largeur: CGFloat

    init(_ nature: Nature, nom: String = "", jour: Jour? = nil, montant: Montant? = nil, largeur: CGFloat) {
        self.nature = nature
        self.nom = nom
        self.jour = jour
        self.montant = montant
        self.largeur = largeur
    }

    /// Un ticket est plus étroit qu'une feuille, et son bas est dentelé.
    private var etroit: Bool { [.ticket, .ticketZ, .ticketCarte].contains(nature) }
    /// Tout grandit avec lui : une feuille fait cent de large.
    private var u: CGFloat { largeur / 100 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(nom.isEmpty ? Textes.Factures.nom(nature) : Typo.afficher(nom))
                .font(.system(size: 11.5 * u, weight: .heavy)).foregroundStyle(Color.encre).lineLimit(2).minimumScaleFactor(0.6)
            if let jour { Text(jour.long).font(.system(size: 8.5 * u, weight: .medium)).foregroundStyle(Color.gris).padding(.top, 3 * u) }
            VStack(alignment: .leading, spacing: 5.5 * u) {
                ForEach([0.92, 0.7, 0.84, 0.56] as [CGFloat], id: \.self) { part in
                    Capsule().fill(Color(0xD8E0EF)).frame(width: (etroit ? 56 : 80) * u * part, height: 3 * u)
                }
            }
            .padding(.top, 12 * u)
            Spacer(minLength: 4 * u)
            if let montant {
                Pointilles().stroke(Color(0xB9C5DE), style: StrokeStyle(lineWidth: max(0.5, 0.8 * u), dash: [3 * u, 2 * u])).frame(height: 1)
                Text(montant.complet).font(.system(size: 13 * u, weight: .heavy)).monospacedDigit().foregroundStyle(Color.encre)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, 6 * u)
            }
        }
        .padding(.horizontal, 10 * u)
        .padding(.top, 11 * u)
        .padding(.bottom, (etroit ? 18 : 10) * u)
        .frame(width: (etroit ? 76 : 100) * u, height: 138 * u, alignment: .topLeading)
        .background { fond.shadow(color: Color(0x0F1450).opacity(0.22), radius: 5 * u, y: 3 * u) }
        .frame(width: largeur)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var fond: some View {
        if etroit { Ticket().fill(.white) } else { RoundedRectangle(cornerRadius: 4 * u).fill(.white) }
    }
}

/// Le dessin d'un genre de papier : la banque pour un relevé, la caisse pour un ticket Z. `cote` : sa largeur.
struct DessinNature: View {
    private let nature: Nature
    private let nom: String
    private let cote: CGFloat

    init(_ nature: Nature, nom: String = "", cote: CGFloat) {
        self.nature = nature
        self.nom = nom
        self.cote = cote
    }

    var body: some View {
        switch nature {
        case .releve: Toile(largeur: cote, dessiner: Dessin.banque)
        case .ticketZ: Toile(largeur: cote, dessiner: Dessin.caisse)
        case .document, .courrier: Toile(largeur: cote, dessiner: Dessin.lettre)
        case .facture, .ticket, .devis, .ticketCarte: DessinPapier(nature, nom: nom, largeur: cote * 0.68).rotationEffect(.degrees(-3))
        }
    }
}

/// Le dessin d'une carte. Une scène prend `cote` en largeur, un papier le prend en hauteur.
struct DessinCarte: View {
    private let carte: AFaire
    private let cote: CGFloat

    init(_ carte: AFaire, cote: CGFloat) {
        self.carte = carte
        self.cote = cote
    }

    /// Le plus grand qui tienne dans cette place.
    static func cote(_ carte: AFaire, dans place: CGSize) -> CGFloat {
        max(20, carte.estPapier ? min(place.height, place.width / 0.95) : min(place.width, place.height / Toile.rapport))
    }

    var body: some View {
        switch carte.quoi {
        case .papiers(let f):
            if carte.estPapier { papiers(f) } else { DessinNature(f.nature, nom: f.nom, cote: cote) }
        case .question: Toile(largeur: cote, dessiner: Dessin.enveloppe)
        case .lettre: Toile(largeur: cote, dessiner: Dessin.lettre)
        case .heures: Toile(largeur: cote, dessiner: Dessin.equipe)
        case .annee(let annee): Toile(largeur: cote) { Dessin.annee($0, annee) }
        }
    }

    /// Celui qu'on cherche devant, les autres derrière, comme un petit tas.
    private func papiers(_ f: Fournisseur) -> some View {
        let p = f.paiements.first, large = cote * 0.94 / 1.38
        return ZStack {
            if f.paiements.count > 2 { feuille(f, f.paiements[2], large).rotationEffect(.degrees(8)).offset(x: cote * 0.05) }
            if f.paiements.count > 1 { feuille(f, f.paiements[1], large).rotationEffect(.degrees(-7)).offset(x: cote * -0.04) }
            feuille(f, p, large).rotationEffect(.degrees(f.paiements.count > 1 ? 1 : -3))
        }
        .frame(width: cote * 0.86, height: cote)
    }

    private func feuille(_ f: Fournisseur, _ p: Paiement?, _ large: CGFloat) -> some View {
        DessinPapier(f.nature, nom: f.nom, jour: p?.jour, montant: p?.montant, largeur: large)
    }
}

extension AFaire {
    /// Une facture se dessine comme un papier debout. Le reste est une scène, couchée.
    var estPapier: Bool { if case .papiers(let f) = quoi { f.nature.estAchat && f.nature != .courrier } else { false } }
}

// MARK: Le crayon

/// Une scène dessinée dans un cadre de 320 sur 216.
private struct Toile: View {
    static let rapport: CGFloat = 216 / 320

    let largeur: CGFloat
    let dessiner: @MainActor (Crayon) -> Void

    var body: some View {
        Canvas { g, taille in
            g.scaleBy(x: taille.width / 320, y: taille.width / 320)
            dessiner(Crayon(g: g))
        }
        .frame(width: largeur, height: largeur * Self.rapport)
        .accessibilityHidden(true)
    }
}

private struct Crayon {
    var g: GraphicsContext

    func plein(_ couleur: UInt32, _ opacite: Double = 1, _ trace: (inout Path) -> Void) {
        g.fill(Path(trace), with: .color(Color(couleur).opacity(opacite)))
    }

    func points(_ couleur: UInt32, _ p: [(CGFloat, CGFloat)]) {
        plein(couleur) { chemin in
            chemin.addLines(p.map { CGPoint(x: $0.0, y: $0.1) })
            chemin.closeSubpath()
        }
    }

    func rect(_ couleur: UInt32, _ x: CGFloat, _ y: CGFloat, _ l: CGFloat, _ h: CGFloat, _ rayon: CGFloat = 0) {
        g.fill(Path(roundedRect: CGRect(x: x, y: y, width: l, height: h), cornerRadius: rayon), with: .color(Color(couleur)))
    }

    func bord(_ couleur: UInt32, _ epais: CGFloat, _ x: CGFloat, _ y: CGFloat, _ l: CGFloat, _ h: CGFloat, _ rayon: CGFloat, _ opacite: Double = 1) {
        g.stroke(Path(roundedRect: CGRect(x: x, y: y, width: l, height: h), cornerRadius: rayon), with: .color(Color(couleur).opacity(opacite)), lineWidth: epais)
    }

    func ovale(_ couleur: UInt32, _ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ opacite: Double = 1) {
        g.fill(Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)), with: .color(Color(couleur).opacity(opacite)))
    }

    func rond(_ couleur: UInt32, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ opacite: Double = 1) { ovale(couleur, x, y, r, r, opacite) }

    func cercle(_ couleur: UInt32, _ epais: CGFloat, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        g.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(Color(couleur)), lineWidth: epais)
    }

    func trait(_ couleur: UInt32, _ epais: CGFloat, _ trace: (inout Path) -> Void) {
        g.stroke(Path(trace), with: .color(Color(couleur)), style: StrokeStyle(lineWidth: epais, lineCap: .round, lineJoin: .round))
    }

    /// Des lignes d'écriture : où elles commencent, leur hauteur, leur longueur.
    func lignes(_ couleur: UInt32, _ epais: CGFloat, _ toutes: [(CGFloat, CGFloat, CGFloat)]) {
        trait(couleur, epais) { p in
            for l in toutes {
                p.move(to: CGPoint(x: l.0, y: l.1))
                p.addLine(to: CGPoint(x: l.0 + l.2, y: l.1))
            }
        }
    }

    func ecrire(_ mot: String, _ couleur: UInt32, _ taille: CGFloat, _ x: CGFloat, _ y: CGFloat, _ ancre: UnitPoint = .center) {
        g.draw(Text(verbatim: mot).font(.system(size: taille, weight: .heavy)).monospacedDigit().foregroundStyle(Color(couleur)), at: CGPoint(x: x, y: y), anchor: ancre)
    }

    /// Le même crayon, posé ailleurs et penché.
    func place(_ x: CGFloat, _ y: CGFloat, angle: Double = 0, echelle: CGFloat = 1) -> Crayon {
        var autre = self
        autre.g.translateBy(x: x, y: y)
        autre.g.rotate(by: .degrees(angle))
        autre.g.scaleBy(x: echelle, y: echelle)
        return autre
    }
}

// MARK: Les scènes

private enum Dessin {
    /// La fleur de la banque.
    private static func fleur(_ c: Crayon, _ x: CGFloat, _ y: CGFloat, _ echelle: CGFloat) {
        for i in 0..<5 { c.place(x, y, angle: Double(i) * 72, echelle: echelle).ovale(0x8B63EE, 0, -10, 6, 9) }
        c.place(x, y, echelle: echelle).rond(0xFFD23F, 0, 0, 4)
    }

    /// Une banque à colonnes, et son relevé en PDF.
    static func banque(_ c: Crayon) {
        c.ovale(0x2A1766, 160, 207, 142, 8, 0.17)
        c.points(0xFFFFFF, [(160, 6), (286, 70), (34, 70)])
        c.points(0xE3D9FF, [(160, 24), (246, 66), (74, 66)])
        fleur(c, 160, 50, 1.05)
        c.rect(0xC9B8FB, 40, 70, 240, 16, 3)
        c.rect(0xA78CF3, 54, 86, 212, 94)
        for x: CGFloat in [62, 112, 176, 226] {
            c.rect(0xFFFFFF, x, 90, 32, 8)
            c.rect(0xFFFFFF, x + 4, 98, 24, 72)
            c.rect(0xFFFFFF, x, 170, 32, 8)
            c.rect(0xDCCFFD, x + 22, 98, 6, 72)
        }
        c.plein(0x4A2FA6) { p in
            p.move(to: CGPoint(x: 146, y: 178))
            p.addLine(to: CGPoint(x: 146, y: 124))
            p.addArc(center: CGPoint(x: 160, y: 124), radius: 14, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            p.addLine(to: CGPoint(x: 174, y: 178))
            p.closeSubpath()
        }
        c.rond(0xFFD23F, 167, 150, 2.5)
        c.rect(0xEEE7FF, 44, 178, 232, 13)
        c.rect(0xC9B8FB, 30, 191, 260, 15, 3)

        let feuille = c.place(212, 112, angle: 8)
        feuille.rect(0xFFFFFF, 0, 0, 76, 94, 5)
        feuille.bord(0x6B48E0, 3.5, 0, 0, 76, 94, 5)
        fleur(feuille, 16, 17, 0.55)
        feuille.lignes(0xB9A6F4, 5, [(32, 17, 30), (12, 38, 52), (12, 52, 52), (12, 66, 36)])
        feuille.ecrire("PDF", 0x4A2FA6, 13, 12, 81, .leading)
    }

    /// La caisse enregistreuse, et le ticket Z qui en sort.
    static func caisse(_ c: Crayon) {
        c.ovale(0x6E1608, 160, 207, 140, 8, 0.17)
        c.points(0xFFFDF8, [(196, 96), (196, 12), (203, 18), (210, 12), (217, 18), (224, 12), (231, 18), (238, 12), (245, 18), (252, 12), (252, 96)])
        c.lignes(0xCFC6B8, 3.5, [(206, 58, 28), (206, 70, 38), (206, 82, 24)])
        c.ecrire("Z", 0xE2452C, 27, 224, 38)
        c.rect(0x38211D, 70, 34, 106, 44, 8)
        c.rect(0x103F33, 79, 43, 88, 26, 4)
        c.ecrire("32319,80", 0x7FF0C0, 16, 162, 56, .trailing)
        c.rect(0x38211D, 116, 78, 14, 14)
        c.points(0xF2664C, [(62, 92), (258, 92), (280, 158), (40, 158)])
        c.points(0xFF8A72, [(62, 92), (258, 92), (261, 101), (59, 101)])
        for l in 0..<3 {
            for n in 0..<4 {
                let i = CGFloat(l), j = CGFloat(n)
                c.rect(0xFFFFFF, 76 - i * 4 + j * (27 + i * 1.5), 107 + i * 15, 21 + i, 10, 3)
            }
        }
        c.rect(0xFFD23F, 200, 107, 42, 10, 3)
        c.rect(0x2CCFAB, 202, 122, 48, 25, 4)
        c.rect(0xC33A22, 30, 158, 260, 48, 7)
        c.rect(0xA92C16, 42, 168, 236, 29, 4)
        c.rect(0xFFD9CF, 138, 178, 44, 9, 4.5)
    }

    private static func billet(_ c: Crayon, _ angle: Double, _ dx: CGFloat, _ couleur: UInt32) {
        let b = c.place(160 + dx, 112, angle: angle)
        b.rect(couleur, -74, -74, 148, 88, 7)
        b.bord(0xFFFFFF, 3, -64, -64, 128, 68, 4, 0.7)
        b.rond(0xFFFFFF, 0, -30, 21, 0.85)
        b.ecrire("€", couleur, 23, 0, -30)
    }

    /// Une enveloppe de billets : c'était pour quoi ?
    static func enveloppe(_ c: Crayon) {
        c.ovale(0x5C0A2C, 160, 207, 134, 8, 0.17)
        c.points(0xB51F55, [(42, 112), (160, 38), (278, 112), (278, 200), (42, 200)])
        billet(c, -13, -30, 0x4FAE7B)
        billet(c, 11, 32, 0xE0A22D)
        billet(c, -1, 0, 0x3F8FD6)
        c.plein(0xFF7FA8) { p in
            p.move(to: CGPoint(x: 42, y: 112))
            p.addLine(to: CGPoint(x: 160, y: 174))
            p.addLine(to: CGPoint(x: 278, y: 112))
            p.addLine(to: CGPoint(x: 278, y: 196))
            p.addQuadCurve(to: CGPoint(x: 268, y: 206), control: CGPoint(x: 278, y: 206))
            p.addLine(to: CGPoint(x: 52, y: 206))
            p.addQuadCurve(to: CGPoint(x: 42, y: 196), control: CGPoint(x: 42, y: 206))
            p.closeSubpath()
        }
        c.plein(0xFF9DBD) { p in
            p.move(to: CGPoint(x: 42, y: 202))
            p.addLine(to: CGPoint(x: 142, y: 144))
            p.addQuadCurve(to: CGPoint(x: 178, y: 144), control: CGPoint(x: 160, y: 134))
            p.addLine(to: CGPoint(x: 278, y: 202))
            p.addQuadCurve(to: CGPoint(x: 268, y: 206), control: CGPoint(x: 275, y: 206))
            p.addLine(to: CGPoint(x: 52, y: 206))
            p.addQuadCurve(to: CGPoint(x: 42, y: 202), control: CGPoint(x: 45, y: 206))
            p.closeSubpath()
        }
        c.rond(0xFFFFFF, 246, 58, 36)
        c.cercle(0x7A0D38, 5, 246, 58, 36)
        c.ecrire("?", 0x7A0D38, 50, 246, 58)
    }

    /// La lettre à signer, et le crayon.
    static func lettre(_ c: Crayon) {
        c.ovale(0x0F1C63, 160, 207, 126, 8, 0.17)
        c.place(160, 110, angle: -6).rect(0xAAB8FF, -68, -94, 136, 188, 8)
        c.rect(0xFFFFFF, 92, 14, 136, 188, 8)
        c.lignes(0x2B3FAE, 9, [(110, 42, 62)])
        c.lignes(0xCCD5FB, 6, [(110, 64, 100), (110, 80, 100), (110, 96, 84), (110, 112, 100), (110, 128, 66)])
        c.trait(0x14246E, 4.5) { p in
            p.move(to: CGPoint(x: 112, y: 176))
            p.addCurve(to: CGPoint(x: 130, y: 168), control1: CGPoint(x: 122, y: 154), control2: CGPoint(x: 132, y: 152))
            p.addCurve(to: CGPoint(x: 144, y: 168), control1: CGPoint(x: 128, y: 184), control2: CGPoint(x: 138, y: 178))
            p.addCurve(to: CGPoint(x: 160, y: 172), control1: CGPoint(x: 150, y: 158), control2: CGPoint(x: 152, y: 182))
            p.addCurve(to: CGPoint(x: 178, y: 170), control1: CGPoint(x: 168, y: 162), control2: CGPoint(x: 170, y: 174))
        }
        c.lignes(0xAAB8FF, 3, [(110, 188, 84)])
        let crayon = c.place(180, 170, angle: 38)
        crayon.points(0xFFE0B0, [(0, 0), (-9, -20), (9, -20)])
        crayon.points(0x14246E, [(0, 0), (-3.5, -8), (3.5, -8)])
        crayon.rect(0xFF5C86, -9, -117, 18, 18, 5)
        crayon.rect(0xFFC531, -9, -104, 18, 84)
        crayon.rect(0xE2A400, 2, -104, 7, 84)
    }

    /// Trois personnes, et l'heure.
    static func equipe(_ c: Crayon) {
        c.ovale(0x04363A, 160, 207, 140, 8, 0.17)
        personne(c, 76, 88, 0.86, habit: 0xFFC531, cheveux: 0x3B2418, peau: 0xE9B48C)
        personne(c, 224, 88, 0.86, habit: 0xFF7A59, cheveux: 0xB5651D, peau: 0xF4CFAE)
        personne(c, 150, 74, 1.04, habit: 0x0B6B72, cheveux: 0x1C1A22, peau: 0xB97A50)
        c.rond(0xFFFFFF, 268, 46, 34)
        c.cercle(0x0B6B72, 5, 268, 46, 34)
        c.trait(0x0B6B72, 5) { p in
            p.move(to: CGPoint(x: 268, y: 26))
            p.addLine(to: CGPoint(x: 268, y: 46))
            p.addLine(to: CGPoint(x: 282, y: 54))
        }
    }

    /// Un buste, la tête à cette place.
    private static func personne(_ c: Crayon, _ x: CGFloat, _ y: CGFloat, _ echelle: CGFloat, habit: UInt32, cheveux: UInt32, peau: UInt32) {
        let p = c.place(x, y, echelle: echelle)
        let pied = (206 - y) / echelle
        p.plein(habit) { t in
            t.move(to: CGPoint(x: -48, y: pied))
            t.addLine(to: CGPoint(x: -48, y: 68))
            t.addQuadCurve(to: CGPoint(x: -14, y: 36), control: CGPoint(x: -46, y: 40))
            t.addLine(to: CGPoint(x: 14, y: 36))
            t.addQuadCurve(to: CGPoint(x: 48, y: 68), control: CGPoint(x: 46, y: 40))
            t.addLine(to: CGPoint(x: 48, y: pied))
            t.closeSubpath()
        }
        // Le tablier.
        p.rect(0xFFFFFF, -24, 62, 48, pied - 62, 5)
        p.trait(0xFFFFFF, 5) { t in
            t.move(to: CGPoint(x: -20, y: 64))
            t.addLine(to: CGPoint(x: -12, y: 38))
            t.move(to: CGPoint(x: 20, y: 64))
            t.addLine(to: CGPoint(x: 12, y: 38))
        }
        p.rect(peau, -10, 18, 20, 24, 8)
        p.rond(cheveux, 0, -4, 30)
        p.ovale(peau, 0, 4, 23, 25)
        p.rond(0x2A1A14, -9, 3, 2.6)
        p.rond(0x2A1A14, 9, 3, 2.6)
        p.trait(0x2A1A14, 2.6) { t in
            t.move(to: CGPoint(x: -7, y: 14))
            t.addQuadCurve(to: CGPoint(x: 7, y: 14), control: CGPoint(x: 0, y: 20))
        }
    }

    /// Le calendrier d'une année : les mois cochés, et ceux qui restent.
    static func annee(_ c: Crayon, _ annee: Int) {
        c.ovale(0x1E1458, 160, 207, 128, 8, 0.17)
        c.place(160, 112, angle: 5).rect(0xB7ACF5, -96, -84, 192, 176, 14)
        c.rect(0xFFFFFF, 62, 24, 196, 180, 14)
        c.rect(0x4A3A9C, 62, 24, 196, 48, 14)
        c.rect(0x4A3A9C, 62, 50, 196, 22)
        c.ecrire(String(annee), 0xFFFFFF, 30, 160, 49)
        for x: CGFloat in [100, 220] { c.rect(0xFFD23F, x - 5, 10, 10, 28, 5) }
        for i in 0..<12 {
            let x = 78 + CGFloat(i % 4) * 42, y = 84 + CGFloat(i / 4) * 38, fait = i < 9
            c.rect(fait ? 0x2CCFAB : 0xE4DFFB, x, y, 36, 30, 7)
            guard fait else { continue }
            c.trait(0xFFFFFF, 4.5) { p in
                p.move(to: CGPoint(x: x + 11, y: y + 15))
                p.addLine(to: CGPoint(x: x + 16, y: y + 20))
                p.addLine(to: CGPoint(x: x + 25, y: y + 10))
            }
        }
    }
}
