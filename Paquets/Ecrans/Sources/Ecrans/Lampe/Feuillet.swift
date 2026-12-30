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

    var body: some View {
        Group {
            if let carte = feuillet.carte { TicketDeCarte(lecture: carte, lu: lu) } else { papier }
        }
        .frame(width: Self.grand.width, height: Self.grand.height)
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
            Text(feuillet.titre).font(.custom("Montserrat-SemiBold", fixedSize: 18))
                .foregroundStyle(Color.encre).lineLimit(2).minimumScaleFactor(0.75)
                .surligne(lu)
            Text(feuillet.sous).font(.system(size: 11.5)).foregroundStyle(Color.encreDouce).lineLimit(2)
                .surligne(lu)
                .padding(.top, 6)
            Griffonnis().padding(.top, 20)
            Spacer(minLength: 0)
            Pointilles().stroke(Color(0xB9C5DE), style: StrokeStyle(lineWidth: 1, dash: [3, 2.5])).frame(height: 1)
                .padding(.bottom, 10)
            pied
            if let page = feuillet.page {
                Text(page).font(.system(size: 10.5)).foregroundStyle(Color.gris).frame(maxWidth: .infinity).padding(.top, 8)
            }
        }
        .padding(17)
    }

    @ViewBuilder private var pied: some View {
        let lignes = feuillet.pied.suffix(3)
        VStack(spacing: 6) {
            ForEach(Array(lignes.enumerated()), id: \.offset) { i, l in
                let forte = i == lignes.count - 1
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(l.nom).font(.system(size: forte ? 12.5 : 12, weight: forte ? .semibold : .regular))
                    Spacer(minLength: 0)
                    Text(l.valeur).font(.system(size: forte ? 17 : 12, weight: forte ? .semibold : .regular)).monospacedDigit()
                        .surligne(lu && !l.valeur.isEmpty)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .foregroundStyle(forte ? Color.encre : .encreDouce)
            }
        }
    }
}

/// Les lignes d'articles, qu'on devine.
private struct Griffonnis: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            ForEach(Array([(0.72, 0.24), (0.57, 0.31), (0.81, 0.2)].enumerated()), id: \.offset) { _, l in
                GeometryReader { g in
                    HStack {
                        Capsule().frame(width: g.size.width * l.0 * 0.72)
                        Spacer(minLength: 0)
                        Capsule().frame(width: g.size.width * l.1 * 0.72)
                    }
                }
                .frame(height: 5.5)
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
    let lu: Bool

    var body: some View {
        VStack(spacing: 7) {
            Text(Textes.TicketCarte.banque).font(.system(size: 14, weight: .medium)).padding(.top, 8)
            if let jour = lecture.jour { Text(jour.complet).surligne(lu) }
            if let nom = lecture.fournisseur { Text(nom.uppercased()).surligne(lu).padding(.top, 6) }
            trait
            Text(Textes.TicketCarte.montant)
            Text(lecture.montant?.complet ?? "").font(.system(size: 18, weight: .semibold)).monospacedDigit().surligne(lu)
            trait
            Text(Textes.TicketCarte.client)
            Text(Textes.TicketCarte.conserver)
        }
        .font(.system(size: 13.5))
        .foregroundStyle(Color.encreDouce)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 18)
    }

    private var trait: some View {
        Pointilles().stroke(Color(0xB9C5DE), style: StrokeStyle(lineWidth: 1, dash: [3, 2.5])).frame(height: 1).padding(.vertical, 5)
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

/// Les vrais papiers sous la lampe : les mêmes coins et le même surligneur que dans la démonstration.
public struct TiragesVue: View {
    private let tirages: [Tirage]
    /// Lus, ou à reprendre.
    private let nets: Bool

    public init(_ tirages: [Tirage], nets: Bool = true) {
        self.tirages = tirages
        self.nets = nets
    }

    public var body: some View {
        let petit = tirages.count > 1
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: petit ? 2 : 1), spacing: 12) {
            ForEach(Array(tirages.enumerated()), id: \.offset) { _, t in
                Image(uiImage: t.image).resizable().scaledToFit()
                    .overlay {
                        GeometryReader { g in
                            ForEach(Array((nets ? t.mots : []).enumerated()), id: \.offset) { _, m in
                                RoundedRectangle(cornerRadius: 3).fill(Color.surligne)
                                    .frame(width: m.width * g.size.width + 6, height: m.height * g.size.height + 3)
                                    .offset(x: m.minX * g.size.width - 3, y: m.minY * g.size.height - 1.5)
                            }
                        }
                        // Le surligneur teinte le papier sans cacher l'encre.
                        .blendMode(.multiply)
                    }
                    .clipShape(.rect(cornerRadius: 3))
                    .shadow(color: .black.opacity(0.42), radius: 16, y: 12)
                    .frame(maxWidth: petit ? 120 : 220, maxHeight: petit ? 124 : 250)
                    .padding(petit ? 8 : 18)
                    .overlay { Coins(long: petit ? 24 : 38, rayon: petit ? 11 : 17).stroke(nets ? Color.menthe : .jaune, style: StrokeStyle(lineWidth: petit ? 4 : 5, lineCap: .round)) }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.top, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityHidden(true)
    }
}
