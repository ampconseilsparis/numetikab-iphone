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

    init(titre: String, sous: String, pied: [Ligne], carte: Lecture? = nil) {
        self.titre = titre
        self.sous = sous
        self.pied = pied
        self.carte = carte
    }

    init(_ l: Lecture) {
        self.init(nature: l.nature, nom: l.fournisseur, debut: l.debut, jour: l.jour, tva: l.tva, montant: l.montant)
        if l.nature == .ticketCarte { carte = l }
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
    var dit: String { ([titre, sous] + pied.map { $0.nom + " " + $0.valeur }).joined(separator: ", ") }
}

/// Le papier, grand quand il est seul, petit quand il y en a plusieurs. C'est une image : ses lettres gardent leur taille.
struct FeuilletVue: View {
    static let grand = CGSize(width: 184, height: 276)
    static let petit = CGSize(width: 118, height: 157)

    let feuillet: Feuillet
    var petit = false
    /// Le robot l'a lu : ce qu'il a compris est surligné.
    var lu = false

    var body: some View {
        let taille = petit ? Self.petit : Self.grand
        Group {
            if let carte = feuillet.carte { TicketDeCarte(lecture: carte, lu: lu) } else { papier }
        }
        .frame(width: taille.width, height: taille.height)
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
            Text(feuillet.titre).font(.custom("Montserrat-SemiBold", fixedSize: petit ? 13.5 : 18))
                .foregroundStyle(Color.encre).lineLimit(2).minimumScaleFactor(0.75)
                .surligne(lu)
            Text(feuillet.sous).font(.system(size: petit ? 9.5 : 11.5)).foregroundStyle(Color.encreDouce).lineLimit(2)
                .surligne(lu)
                .padding(.top, petit ? 4 : 6)
            Griffonnis(petit: petit).padding(.top, petit ? 13 : 20)
            Spacer(minLength: 0)
            Pointilles().stroke(Color(0xB9C5DE), style: StrokeStyle(lineWidth: 1, dash: [3, 2.5])).frame(height: 1)
                .padding(.bottom, petit ? 7 : 10)
            pied
        }
        .padding(petit ? 12 : 17)
    }

    @ViewBuilder private var pied: some View {
        let lignes = petit ? feuillet.pied.suffix(1) : feuillet.pied.suffix(3)
        VStack(spacing: petit ? 0 : 6) {
            ForEach(Array(lignes.enumerated()), id: \.offset) { i, l in
                let forte = i == lignes.count - 1
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(petit && l.nom == Textes.Envoi.total ? Textes.Envoi.totalCourt : l.nom)
                        .font(.system(size: petit ? 9.5 : forte ? 12.5 : 12, weight: forte && !petit ? .semibold : .regular))
                    Spacer(minLength: 0)
                    Text(l.valeur).font(.system(size: petit ? 13.5 : forte ? 17 : 12, weight: forte ? .semibold : .regular)).monospacedDigit()
                        .surligne(lu)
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
    let petit: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: petit ? 6 : 11) {
            ForEach(Array([(0.72, 0.24), (0.57, 0.31), (0.81, 0.2)].enumerated()), id: \.offset) { _, l in
                GeometryReader { g in
                    HStack {
                        Capsule().frame(width: g.size.width * l.0 * (petit ? 1 : 0.72))
                        Spacer(minLength: 0)
                        if !petit { Capsule().frame(width: g.size.width * l.1 * 0.72) }
                    }
                }
                .frame(height: petit ? 3.5 : 5.5)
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
    case lu
    /// Pris, mais illisible : il est à reprendre.
    case refus

    /// La photo est prise : le papier recule, et laisse la place au panneau.
    var prise: Bool { self == .lu || self == .refus }
}

/// Un papier, ou quatre côte à côte, chacun entre ses coins.
struct PapiersEclaires: View {
    let feuillets: [Feuillet]
    let lumiere: Lumiere

    private static let inclinaisons = [-2.4, 1.6, 1.2, -1.4]

    var body: some View {
        let petit = feuillets.count > 1
        Group {
            if petit {
                Grid(horizontalSpacing: 14, verticalSpacing: 9) {
                    ForEach(0..<(feuillets.count + 1) / 2, id: \.self) { rang in
                        GridRow {
                            ForEach(rang * 2..<min(feuillets.count, rang * 2 + 2), id: \.self) { i in
                                un(feuillets[i], petit: true).rotationEffect(.degrees(Self.inclinaisons[i % 4]))
                            }
                        }
                    }
                }
            } else if let f = feuillets.first {
                un(f, petit: false).rotationEffect(.degrees(f.carte == nil ? 0 : -2.6))
            }
        }
        .scaleEffect(lumiere.prise ? (petit ? 0.8 : 0.85) : 1, anchor: .top)
        .frame(height: Self.hauteur(feuillets.count, lumiere), alignment: .top)
    }

    /// La place qu'ils prennent, coins compris.
    static func hauteur(_ n: Int, _ l: Lumiere) -> CGFloat {
        let rangs = CGFloat((n + 1) / 2)
        let pleine = n > 1 ? rangs * 173 + (rangs - 1) * 9 : 320
        return l.prise ? pleine * (n > 1 ? 0.8 : 0.85) : pleine
    }

    private func un(_ f: Feuillet, petit: Bool) -> some View {
        FeuilletVue(feuillet: f, petit: petit, lu: lumiere == .lu)
            .blur(radius: lumiere == .refus ? 2.2 : 0)
            .padding(.horizontal, petit ? 8 : 26)
            .padding(.vertical, petit ? 8 : 22)
            .overlay {
                // Le ticket de carte n'est pas le bon papier : il n'a pas ses coins une fois lu.
                if f.carte == nil || !lumiere.prise {
                    Coins(long: petit ? 24 : 38, rayon: petit ? 11 : 17)
                        .stroke(lumiere == .vise || lumiere == .refus ? Color.jaune : .menthe, style: StrokeStyle(lineWidth: petit ? 4 : 5, lineCap: .round))
                }
            }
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
