import Foundation
import Noyau

/// Les achats, un par un, et réunis par fournisseur : le mois demandé et le reste de l'année ensemble.
extension Espace {
    /// Un paiement et son papier, ou un papier arrivé sans paiement en face.
    struct Achat: Hashable, Identifiable {
        var id: String
        var nom: String
        var nature: Nature
        var jour: Jour?
        var montant: Montant?
        var moyen: String?
        var etat: EtatPaiement?
        var papier: Papier?
        var ou = ""
        var mot: String?
        /// Ce qui le réunit aux autres factures du même fournisseur. Vide pour un papier arrivé sans paiement en face.
        var chez = ""
        /// Son fournisseur a reçu le mail, ou son fichier se lit : il n'a plus à la chercher.
        var demande = false

        var manque: Bool { etat == nil && papier == nil }
        /// Il faut encore le montrer.
        var aEnvoyer: Bool { manque && !demande }
    }

    /// Tout ce qu'on attend d'un même fournisseur.
    struct Chez: Hashable, Identifiable {
        /// Son nom sans accent ni forme juridique : c'est lui qui réunit.
        var id: String
        var nom: String
        /// Janvier d'abord, puis février : l'ordre du calendrier.
        var achats: [Achat] = []
        /// De quoi tout demander d'un coup.
        var geste: Geste?
        /// Celles qu'il peut encore envoyer.
        var manquent = 0
        /// Demandées au fournisseur, ou dans un fichier qui se lit.
        var demandees = 0
        /// Ce qui n'est pas arrivé.
        var montant = Montant.zero
        /// Ce qui décide de sa place : la facture qu'il vient de montrer compte encore, sa ligne ne bouge pas sous son doigt.
        var poids = Montant.zero
    }

    /// Une ligne de « À envoyer » : tout un fournisseur, ou une seule facture.
    enum LigneDAchat: Hashable, Identifiable {
        case chez(Chez)
        case une(Achat)

        var id: String {
            switch self {
            case .chez(let c): Self.id(chez: c.id)
            case .une(let a): a.id
            }
        }

        static func id(chez clef: String) -> String { "chez-" + clef }
    }

    /// Les factures d'un fournisseur, un mois à la fois.
    struct MoisDAchats: Hashable, Identifiable {
        /// Vide : le cabinet n'a pas leur date.
        var jour: Jour?
        /// Celui d'au-dessus.
        var apres: Jour?
        var achats: [Achat]
        var id: String { jour.map { "\($0.annee)-\($0.mois)" } ?? "" }
    }

    /// Ses propres factures, quand il en a envoyé. Ce ne sont pas des achats : elles se retrouvent au bout de la liste.
    var ventes: [Achat] {
        papiers.filter { Pochette($0.nature) == .achats && $0.sens == .vente }.sorted { $0.jour < $1.jour }.map { Achat($0) }
    }

    /// Tous les achats, janvier d'abord : le mois demandé, le reste de l'année, et ce qui est arrivé en plus. Ceux sans date sont au bout.
    var achats: [Achat] {
        let jour = aujourdhui, connus = Dictionary(papiers.map { ($0.id, $0) }) { a, _ in a }
        var lignes: [Achat] = [], ranges: Set<Papier.ID> = []
        func poser(_ f: Fournisseur, demande: Bool) {
            let clef = f.clef
            for p in f.paiements {
                var a = Achat(id: p.id, nom: f.nom, nature: f.nature, jour: p.jour, montant: p.montant, moyen: p.moyen, etat: p.etat, ou: f.ou, mot: f.mot, chez: clef, demande: demande)
                if case .recu(let id)? = p.etat {
                    ranges.insert(id)
                    a.papier = connus[id]
                }
                lignes.append(a)
            }
        }
        for f in mois?.fournisseurs ?? [] where f.nature.estAchat { poser(f, demande: false) }
        if let bilan {
            // Un geste et un fournisseur du mois peuvent porter le même identifiant : on ne les compare jamais.
            let demandes = Set(bilan.gestes.filter(\.estDemande).map(\.id))
            for f in bilan.fournisseurs { poser(f, demande: demandes.contains(f.id)) }
        }
        for p in papiers where Pochette(p.nature) == .achats && p.sens == .achat && !ranges.contains(p.id) { lignes.append(Achat(p)) }
        return lignes.sorted { ($0.jour ?? jour) < ($1.jour ?? jour) }
    }

    /// Ce qui a été payé ce mois-là et dont la facture n'est pas arrivée.
    var sansFactureDuMois: Montant {
        (mois?.fournisseurs ?? []).filter { $0.nature.estAchat }.compactMap(\.montantManquant).reduce(.zero, +)
    }

    /// Avec le reste de l'année : ce que dit la pochette.
    var sansFacture: Montant { (bilan?.gestes ?? []).reduce(sansFactureDuMois) { $0 + $1.poidsAMontrer } }

    // MARK: Par fournisseur

    /// Une ligne par fournisseur, le plus gros de ce qui manque en haut. `tenue` : la facture qu'il a touchée.
    static func ranger(_ achats: [Achat], _ gestes: [Geste], tenue: Paiement.ID? = nil) -> [Chez] {
        var tous: [Chez] = [], rang: [String: Int] = [:]
        func place(_ clef: String, _ nom: String) -> Int {
            if let i = rang[clef] { return i }
            rang[clef] = tous.count
            tous.append(Chez(id: clef, nom: nom))
            return tous.count - 1
        }
        for a in achats where !a.chez.isEmpty {
            let i = place(a.chez, a.nom), m = a.montant ?? .zero
            tous[i].achats.append(a)
            if a.manque || a.id == tenue { tous[i].poids = tous[i].poids + m }
            guard a.manque else { continue }
            tous[i].montant = tous[i].montant + m
            if a.demande { tous[i].demandees += 1 } else { tous[i].manquent += 1 }
        }
        for g in gestes where g.genre != .chiffres {
            // Tout est arrivé, et le cabinet n'en donne que le nombre : il n'y a rien à montrer.
            if g.paiements == nil, g.etat == .recu { continue }
            let i = place(g.clef, g.nom)
            if tous[i].geste == nil { tous[i].geste = g }
            guard g.paiements == nil, g.etat != .force else { continue }
            tous[i].poids = tous[i].poids + g.montantManquant
            tous[i].montant = tous[i].montant + g.montantManquant
            if g.estDemande { tous[i].demandees += g.aTrouver } else { tous[i].manquent += g.aMontrer }
        }
        return tous.sorted { a, b in
            if a.poids != b.poids { return a.poids > b.poids }
            return a.manquent != b.manquent ? a.manquent > b.manquent : a.nom < b.nom
        }
    }

    var parFournisseur: [Chez] { Self.ranger(achats, bilan?.gestes ?? [], tenue: ligne) }
    func chez(_ clef: String) -> Chez? { parFournisseur.first { $0.id == clef } }

    /// Ses paiements ont leur page. Le stock, la caisse, et un geste dont le cabinet ne donne que le nombre gardent la leur.
    func page(de g: Geste) -> Page { g.paiements == nil ? .geste(g.id) : .fournisseur(g.clef) }

    /// « À envoyer », puis ce qui est déjà demandé. Une seule facture a sa propre ligne ; ce qu'il cherche par sa somme ou sa date aussi.
    func lignes(_ tous: [Chez]) -> (aEnvoyer: [LigneDAchat], demandees: [LigneDAchat]) {
        let mots = motsCherches
        var ici: [LigneDAchat] = [], partis: [LigneDAchat] = []
        for c in tous {
            // La ligne touchée reste, même si son papier vient d'arriver.
            let siennes = c.achats.filter { $0.aEnvoyer || $0.id == ligne }, reste = c.manquent > 0 || !siennes.isEmpty
            guard reste || c.demandees > 0 else { continue }
            if !mots.isEmpty, !Self.repond(mots, [c.nom]) {
                ici += trouves(siennes).map { .une($0) }
                partis += trouves(c.achats.filter { $0.manque && $0.demande && $0.id != ligne }).map { .une($0) }
            } else if !reste {
                partis.append(.chez(c))
            } else if siennes.count == 1, c.manquent <= 1, c.demandees == 0 {
                ici.append(.une(siennes[0]))
            } else {
                ici.append(.chez(c))
            }
        }
        return (ici, partis)
    }

    /// « 20 factures », « 12 loyers » : ce qui n'est pas arrivé chez lui.
    func combien(_ c: Chez) -> String {
        let n = c.manquent + c.demandees
        if let p = c.geste?.piece, p == .releve || p == .echeancier { return Textes.Bilan.combien(n, p) }
        return Textes.Accueil.factures(n, c.achats.first { $0.manque }?.nature ?? .facture, nil)
    }

    /// Sous son nom : « 28 factures à télécharger », « 3 factures, par carte », « 3 à envoyer, 17 demandées ».
    func resume(_ c: Chez) -> String {
        guard c.manquent > 0 else { return c.geste.map { Textes.Bilan.etat($0, aujourdhui: aujourdhui) } ?? Textes.Pochettes.demandees }
        if c.demandees > 0 { return Textes.Pochettes.resume(c.manquent, demandees: c.demandees) }
        // Tout vient de l'année : le geste dit comment les avoir d'un coup. Un relevé couvre tout, même s'il n'en manque que quelques-unes.
        if let g = c.geste, g.etat == nil, !g.unParUn, c.manquent == g.aMontrer, c.manquent == g.manquent || g.suffitDUn { return Textes.Bilan.resume(g) }
        let siennes = c.achats.filter(\.aEnvoyer), moyens = Set(siennes.map(\.moyen))
        return Textes.Pochettes.factures(c.manquent, siennes.first?.nature ?? .facture, moyens.count == 1 ? siennes.first?.moyen : nil)
    }

    /// Ce que montre sa page : ce qui manque, ce qu'il n'a pas, et celle qu'il vient de montrer.
    func montres(_ c: Chez) -> [MoisDAchats] { Self.parMois(c.achats.filter { !$0.arrive || $0.id == ligne }) }

    /// Combien il en manque chaque mois, du début de l'exercice à aujourd'hui. Vide si tout est du même mois, ou sur trop de mois pour se lire.
    func colonnes(_ c: Chez) -> [CarteMois.Colonne] {
        func rang(_ j: Jour) -> Int { j.annee * 12 + j.mois - 1 }
        let rangs = c.achats.filter(\.manque).compactMap { $0.jour.map(rang) }
        guard let ancien = rangs.min(), let dernier = rangs.max(), dernier > ancien else { return [] }
        let fin = bilan?.dernierJour.map(rang), debut = min(ancien, fin.map { $0 - 11 } ?? ancien), bout = max(dernier, min(fin ?? dernier, rang(aujourdhui)))
        guard bout - debut < 15 else { return [] }
        return (debut...bout).map { r in CarteMois.Colonne(id: r, lettre: Textes.Bilan.lettres[r % 12], nombre: rangs.count { $0 == r }) }
    }

    /// Un mois après l'autre, dans l'ordre de la liste. Une facture sans date a sa place à elle, où qu'elle tombe.
    static func parMois(_ achats: [Achat]) -> [MoisDAchats] {
        var mois: [MoisDAchats] = [], rang: [String: Int] = [:]
        for a in achats {
            let m = MoisDAchats(jour: a.jour, apres: mois.last?.jour, achats: [a])
            if let i = rang[m.id] {
                mois[i].achats.append(a)
            } else {
                rang[m.id] = mois.count
                mois.append(m)
            }
        }
        return mois
    }

    /// « 5 fournisseurs en font plus de la moitié ». Vide quand ça n'apprend rien.
    static func gros(_ chez: [Chez]) -> Int? {
        let sommes = chez.map(\.montant.centimes).filter { $0 > 0 }.sorted(by: >), total = sommes.reduce(0, +)
        guard sommes.count >= 8 else { return nil }
        var n = 0, somme = 0
        while somme * 2 <= total, n < sommes.count {
            somme += sommes[n]
            n += 1
        }
        return n > 1 && n * 3 <= sommes.count ? n : nil
    }
}

extension Espace.Achat {
    /// Un papier arrivé sans paiement en face.
    init(_ p: Papier) {
        self.init(id: "papier-" + p.id, nom: p.fournisseur, nature: p.nature, jour: p.jour, montant: p.montant, etat: .recu(papier: p.id), papier: p)
    }

    /// Ce qu'il en a dit, s'il ne l'a pas.
    var dit: Motif? { if case .explique(let m)? = etat { m } else { nil } }
    /// Elle est là, ou en route.
    var arrive: Bool { !manque && dit == nil }
}

extension Geste {
    /// Son fournisseur a reçu le mail, ou son fichier se lit.
    var estDemande: Bool { etat == .demande || etat == .lecture }

    /// Ce qu'il doit encore montrer. Rien pour le stock et la caisse, ni quand c'est déjà demandé.
    var aMontrer: Int {
        guard genre != .chiffres, !estDemande else { return 0 }
        return paiements?.count { $0.etat == nil } ?? (etat == nil ? aTrouver : 0)
    }

    var poidsAMontrer: Montant {
        guard genre != .chiffres, !estDemande else { return .zero }
        guard let paiements else { return etat == nil ? montantManquant : .zero }
        return paiements.filter { $0.etat == nil }.compactMap(\.montant).reduce(.zero, +)
    }
}

extension BilanEnCours {
    /// Tout ce qu'il doit encore montrer pour l'année.
    var aEnvoyer: Int { gestes.reduce(0) { $0 + $1.aMontrer } }
}
