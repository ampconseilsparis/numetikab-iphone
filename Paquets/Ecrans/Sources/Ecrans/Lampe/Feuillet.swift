import Noyau
import SwiftUI

/// Un papier dessiné : son nom, sa date, et ce qui est écrit en bas.
struct Feuillet: Hashable {
    struct Ligne: Hashable {
        var nom: String
        var valeur: String
    }

    var titre: String
    var sous: String
    /// La dernière ligne est la plus importante.
    var pied: [Ligne]
    /// Un ticket de carte se dessine autrement : centré, en lignes.
    var carte: Lecture?
    /// « Page 1 sur 3 », tout en bas.
    var page: String?

    init(titre: String, sous: String, pied: [Ligne], carte: Lecture? = nil) {
        self.titre = titre
        self.sous = sous
        self.pied = pied
        self.carte = carte
    }

    init(_ l: Lecture) {
        self.init(nature: l.nature, nom: l.fournisseur, debut: l.debut, jour: l.jour, tva: l.tva, montant: l.montant)
        if l.nature == .ticketCarte { carte = l }
        guard let numero = l.folio.numero, let sur = l.folio.sur else { return }
        page = Textes.Envoi.page(numero, sur: sur)
        // Le total n'est que sur la dernière.
        if l.folio.suite { pied = [Ligne(nom: Textes.Envoi.aReporter, valeur: "")] }
    }

    init(_ p: Papier) { self.init(nature: p.nature, nom: p.fournisseur, debut: p.debut, jour: p.jour, tva: p.tva, montant: p.montant) }

    init(_ d: DocumentClient) { self.init(titre: d.nom, sous: d.sous, pied: d.lignes.map { Ligne(nom: $0.nom, valeur: $0.valeur) }) }

    init(_ c: Courrier) {
        self.init(titre: c.expediteur, sous: Textes.Questions.courrierDu(c), pied: [Ligne(nom: Textes.Envoi.aPayer, valeur: c.sujet)]
            + (c.montant.map { [Ligne(nom: Textes.Envoi.montant, valeur: $0.rond)] } ?? []))
    }

    private init(nature: Nature, nom: String?, debut: Jour?, jour: Jour?, tva: Montant?, montant: Montant?) {
        titre = nom ?? Textes.Factures.nom(nature)
        if nature == .releve, let jour {
            sous = Textes.Envoi.quoi(nature, debut, jour)
            pied = (debut.map { [Ligne(nom: Textes.Envoi.du, valeur: $0.long)] } ?? []) + [Ligne(nom: Textes.Envoi.au, valeur: jour.long)]
        } else {
            if nature == .ticketZ, let jour, nom == nil {
                // Il ne porte pas le nom de la caisse, déjà écrit en titre : en dessous, on dit ce qu'il couvre.
                sous = Textes.Envoi.periode(nature, debut, jour)
            } else {
                sous = jour.map { Textes.Envoi.quoi(nature, debut, $0) } ?? Textes.Factures.nom(nature)
            }
            pied = nature == .document ? [] : (tva.map { [Ligne(nom: Textes.Envoi.tva, valeur: $0.complet)] } ?? [])
                + [Ligne(nom: nature == .ticketZ ? Textes.Envoi.totalCourt : Textes.Envoi.total, valeur: montant?.complet ?? Textes.Envoi.sansMontant)]
        }
    }

    /// Ce qui se lit à voix haute.
    var dit: String { ([titre, sous] + pied.map { $0.nom + " " + $0.valeur } + [page].compactMap { $0 }).joined(separator: ", ") }
}

/// Le papier. C'est une image : ses lettres gardent leur taille.
struct FeuilletVue: View {
    static let grand = CGSize(width: 184, height: 276)

    let feuillet: Feuillet
    /// Le robot l'a lu : ce qu'il a compris est surligné.
    var lu = false
    /// Le nom, puis la date, puis le total : combien sont déjà surlignés.
    var zones = 3
    /// Dessiné plus grand, et non pas étiré : ses lettres restent nettes.
    var zoom: CGFloat = 1

    /// Pour qu'il remplisse cette place.
    static func zoom(_ place: CGSize) -> CGFloat { max(0.2, min(place.width / grand.width, place.height / grand.height)) }

    var body: some View {
        Group {
            if let carte = feuillet.carte { TicketDeCarte(lecture: carte, lu: lu ? zones : 0, zoom: zoom) } else { papier }
        }
        .frame(width: Self.grand.width * zoom, height: Self.grand.height * zoom)
        .background {
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [.white, Color(0xF4F7FD)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.42), radius: 16, y: 12)
        }
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(feuillet.dit)
    }

    private var papier: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(feuillet.titre).font(.custom("Montserrat-SemiBold", fixedSize: 18 * zoom))
                .foregroundStyle(Color.encre).lineLimit(2).minimumScaleFactor(0.75)
                .surligne(lu && zones > 0)
            Text(feuillet.sous).font(.system(size: 11.5 * zoom)).foregroundStyle(Color.encreDouce).lineLimit(2)
                .surligne(lu && zones > 1)
                .padding(.top, 6 * zoom)
            Griffonnis(zoom: zoom).padding(.top, 20 * zoom)
            Spacer(minLength: 0)
            Pointilles().stroke(Color(0xB9C5DE), style: StrokeStyle(lineWidth: 1, dash: [3, 2.5])).frame(height: 1)
                .padding(.bottom, 10 * zoom)
            pied
            if let page = feuillet.page {
                Text(page).font(.system(size: 10.5 * zoom)).foregroundStyle(Color.gris).frame(maxWidth: .infinity).padding(.top, 8 * zoom)
            }
        }
        .padding(17 * zoom)
    }

    @ViewBuilder private var pied: some View {
        let lignes = feuillet.pied.suffix(3)
        VStack(spacing: 6 * zoom) {
            ForEach(Array(lignes.enumerated()), id: \.offset) { i, l in
                ligne(l, forte: i == lignes.count - 1)
            }
        }
    }

    private func ligne(_ l: Feuillet.Ligne, forte: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6 * zoom) {
            Text(l.nom).font(.system(size: (forte ? 12.5 : 12) * zoom, weight: forte ? .semibold : .regular))
            Spacer(minLength: 0)
            Text(l.valeur).font(.system(size: (forte ? 17 : 12) * zoom, weight: forte ? .semibold : .regular)).monospacedDigit()
                .surligne(lu && zones > 2 && !l.valeur.isEmpty)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.55)
        .foregroundStyle(forte ? Color.encre : .encreDouce)
    }
}

/// Les lignes d'articles, qu'on devine.
private struct Griffonnis: View {
    let zoom: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 11 * zoom) {
            ForEach(Array([(0.72, 0.24), (0.57, 0.31), (0.81, 0.2)].enumerated()), id: \.offset) { _, l in
                GeometryReader { g in
                    HStack {
                        Capsule().frame(width: g.size.width * l.0 * 0.72)
                        Spacer(minLength: 0)
                        Capsule().frame(width: g.size.width * l.1 * 0.72)
                    }
                }
                .frame(height: 5.5 * zoom)
            }
        }
        .foregroundStyle(Color(0xD3DCEE))
    }
}

nonisolated struct Pointilles: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.midY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        }
    }
}

/// Le ticket qui sort du terminal : il dit qu'on a payé, pas ce qu'on a acheté.
private struct TicketDeCarte: View {
    let lecture: Lecture
    /// Combien de zones sont surlignées : le nom, la date, le montant.
    let lu: Int
    let zoom: CGFloat

    var body: some View {
        VStack(spacing: 7 * zoom) {
            Text(Textes.TicketCarte.banque).font(.system(size: 14 * zoom, weight: .medium)).padding(.top, 8 * zoom)
            if let jour = lecture.jour { Text(jour.complet).surligne(lu > 1) }
            if let nom = lecture.fournisseur { Text(nom.uppercased()).surligne(lu > 0).padding(.top, 6 * zoom) }
            trait
            Text(Textes.TicketCarte.montant)
            Text(lecture.montant?.complet ?? "").font(.system(size: 18 * zoom, weight: .semibold)).monospacedDigit().surligne(lu > 2)
            trait
            Text(Textes.TicketCarte.client)
            Text(Textes.TicketCarte.conserver)
        }
        .font(.system(size: 13.5 * zoom))
        .foregroundStyle(Color.encreDouce)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 18 * zoom)
    }

    private var trait: some View {
        Pointilles().stroke(Color(0xB9C5DE), style: StrokeStyle(lineWidth: 1, dash: [3, 2.5])).frame(height: 1).padding(.vertical, 5 * zoom)
    }
}

extension View {
    /// Un coup de surligneur, de gauche à droite.
    func surligne(_ oui: Bool) -> some View {
        background(alignment: .leading) {
            RoundedRectangle(cornerRadius: 3).fill(Color.surligne)
                .padding(.horizontal, -3)
                .padding(.vertical, -1)
                .scaleEffect(x: oui ? 1 : 0, anchor: .leading)
                .opacity(oui ? 1 : 0)
        }
    }
}

// MARK: Les coins de l'appareil photo

nonisolated struct Coins: Shape {
    var long: CGFloat = 38
    var rayon: CGFloat = 17

    func path(in r: CGRect) -> Path {
        Path { p in
            // Haut gauche, haut droite, bas droite, bas gauche : une branche, l'arrondi, l'autre branche.
            for (coin, versX, versY) in [
                (CGPoint(x: r.minX, y: r.minY), 1.0, 1.0), (CGPoint(x: r.maxX, y: r.minY), -1.0, 1.0),
                (CGPoint(x: r.maxX, y: r.maxY), -1.0, -1.0), (CGPoint(x: r.minX, y: r.maxY), 1.0, -1.0),
            ] {
                p.move(to: CGPoint(x: coin.x, y: coin.y + versY * long))
                p.addLine(to: CGPoint(x: coin.x, y: coin.y + versY * rayon))
                p.addQuadCurve(to: CGPoint(x: coin.x + versX * rayon, y: coin.y), control: coin)
                p.addLine(to: CGPoint(x: coin.x + versX * long, y: coin.y))
            }
        }
    }
}

/// Ce que devient un papier sous la lampe.
public enum Lumiere: Hashable, Sendable {
    /// Il cherche : les coins sont jaunes.
    case vise
    /// C'est net : ils passent au vert.
    case net
    /// Le déclic.
    case eclair
    case lu
    /// Pris, mais illisible : il est à reprendre.
    case refus

    /// La photo est prise : le papier recule, et laisse la place au panneau.
    var prise: Bool { self == .lu || self == .refus }
}

/// Un papier entre ses coins.
struct PapierEclaire: View {
    let feuillet: Feuillet
    let lumiere: Lumiere

    /// La place qu'il prend, coins compris.
    static func hauteur(_ l: Lumiere) -> CGFloat { l.prise ? 272 : 320 }

    var body: some View {
        FeuilletVue(feuillet: feuillet, lu: lumiere == .lu)
            .overlay { RoundedRectangle(cornerRadius: 3).fill(.white).opacity(lumiere == .eclair ? 0.9 : 0) }
            .blur(radius: lumiere == .refus ? 2.2 : 0)
            .padding(.horizontal, 26)
            .padding(.vertical, 22)
            .overlay {
                // Le ticket de carte n'est pas le bon papier : il n'a pas ses coins une fois lu.
                if feuillet.carte == nil || !lumiere.prise {
                    Coins().stroke(lumiere == .vise || lumiere == .refus ? Color.jaune : .menthe, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                }
            }
            .rotationEffect(.degrees(feuillet.carte == nil ? 0 : -2.6))
            .scaleEffect(lumiere.prise ? 0.85 : 1, anchor: .top)
            .frame(height: Self.hauteur(lumiere), alignment: .top)
    }
}

// MARK: Un vrai papier

/// Un papier photographié, remis droit, et la place des mots que le robot a compris.
public struct Tirage {
    let image: UIImage
    let mots: [CGRect]

    public init(_ image: UIImage, mots: [CGRect]) {
        self.image = image
        self.mots = mots
    }
}

/// Les vrais papiers choisis dans l'iPhone, à la place du cadre vide : ce qui est compris s'y allume.
public struct TiragesVue: View {
    private let tirages: [Tirage]
    /// Lus, ou à reprendre.
    private let nets: Bool
    private let cadre: CGRect

    public init(_ tirages: [Tirage], nets: Bool = true, cadre: CGRect) {
        self.tirages = tirages
        self.nets = nets
        self.cadre = cadre
    }

    public var body: some View {
        let petit = tirages.count > 1
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: petit ? 2 : 1), spacing: 14) {
            // Au-delà de quatre, ils ne se verraient plus.
            ForEach(Array(tirages.prefix(4).enumerated()), id: \.offset) { _, t in
                Image(uiImage: t.image).resizable().scaledToFit()
                    .overlay { MotsLus(mots: t.mots, allumes: nets ? t.mots.count : 0) }
                    .clipShape(.rect(cornerRadius: 3))
                    .shadow(color: .black.opacity(0.42), radius: 16, y: 12)
                    .frame(maxHeight: petit ? (cadre.height - 14) / 2 : cadre.height)
            }
        }
        .frame(width: cadre.width, height: cadre.height)
        .position(x: cadre.midX, y: cadre.midY)
        .accessibilityHidden(true)
    }
}

/// Les mots compris, allumés sur la photo du papier.
struct MotsLus: View {
    let mots: [CGRect]
    /// Combien le sont déjà.
    let allumes: Int

    var body: some View {
        GeometryReader { g in
            ForEach(Array(mots.enumerated()), id: \.offset) { i, m in
                RoundedRectangle(cornerRadius: 5).fill(Color(0x40E2BA).opacity(0.3))
                    .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Color(0x14BE96).opacity(0.85), lineWidth: 2) }
                    .frame(width: m.width * g.size.width + 10, height: m.height * g.size.height + 6)
                    .scaleEffect(x: i < allumes ? 1 : 0.3, anchor: .leading)
                    .opacity(i < allumes ? 1 : 0)
                    .offset(x: m.minX * g.size.width - 5, y: m.minY * g.size.height - 3)
            }
        }
    }
}
