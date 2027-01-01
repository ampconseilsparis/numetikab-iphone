// Ce qui se calcule à partir de la liste du serveur : l'ordre des lignes, ce qui reste, où en est l'année.

extension Fournisseur {
    /// Les papiers que le client peut encore envoyer.
    public var manquants: [Paiement] { paiements.filter { $0.etat == nil } }

    /// Ceux qui attendent le réseau.
    public var enRoute: Int { paiements.count { $0.enRoute } }

    /// Ce que pèsent les papiers qui manquent. Vide pour un relevé ou un ticket Z, dont on ne sait pas le montant.
    public var montantManquant: Montant? {
        let sommes = manquants.compactMap(\.montant)
        return sommes.isEmpty ? nil : sommes.reduce(.zero, +)
    }
}

extension Paiement {
    public var enRoute: Bool { if case .attend = etat { true } else { false } }
    public var estRecu: Bool { if case .recu = etat { true } else { false } }
    public var estExplique: Bool { if case .explique = etat { true } else { false } }
    /// Le cabinet n'a pas encore son papier, et le client n'a pas dit qu'il ne l'aurait pas.
    public var manque: Bool { !estRecu && !estExplique }
}

public enum Regroupement {
    /// Une ligne par fournisseur, les plus gros montants d'abord. Le relevé puis le ticket Z passent devant : sans eux, rien ne se vérifie.
    /// Un document que le cabinet demande passe avant tout le reste : quelqu'un l'attend.
    /// Une ligne par document, par banque et par caisse, même s'ils portent le même nom.
    public static func ranger(_ liste: [Fournisseur]) -> [Fournisseur] {
        var groupes: [Fournisseur] = [], rang: [String: Int] = [:]
        for f in liste {
            let cle = f.nature.estAchat ? clef(f.nom) : f.nature.rawValue + " " + f.id
            if let i = rang[cle] {
                groupes[i].paiements += f.paiements
            } else {
                rang[cle] = groupes.count
                groupes.append(f)
            }
        }
        for i in groupes.indices {
            groupes[i].paiements.sort { ($0.jour?.rang ?? 0, $0.id) < ($1.jour?.rang ?? 0, $1.id) }
        }
        return groupes.enumerated().sorted { a, b in
            let (x, y) = (a.element, b.element)
            if place(x.nature) != place(y.nature) { return place(x.nature) < place(y.nature) }
            let (m, n) = (x.montantManquant ?? .zero, y.montantManquant ?? .zero)
            return m == n ? a.offset < b.offset : m > n
        }.map { $0.element }
    }

    private static func place(_ n: Nature) -> Int {
        switch n {
        case .document: 0
        case .releve: 1
        case .ticketZ: 2
        default: 3
        }
    }

    private static let formes: Set<String> = ["sarl", "sas", "sasu", "eurl", "sa", "sci", "snc", "ets", "etablissements", "societe", "ste"]

    /// « SARL Halles Moreau » et « HALLES MOREAU » sont le même fournisseur. Un nom qui n'est fait que de ces mots les garde.
    public static func clef(_ nom: String) -> String {
        let tous = nom.mots, siens = tous.filter { !formes.contains($0) }
        return (siens.isEmpty ? tous : siens).joined(separator: " ")
    }
}

extension Fournisseur {
    /// Le mois et le reste de l'année se rejoignent par elle.
    public var clef: String { Regroupement.clef(nom) }
}

extension Geste {
    public var clef: String { Regroupement.clef(nom) }
}

extension String {
    /// Les mots, sans accent, sans majuscule, sans ponctuation.
    var mots: [String] { simplifie.split { !($0.isLetter || $0.isNumber) }.map(String.init) }
}

/// Un paiement dont il a dit pourquoi il n'a pas le papier.
public struct PaiementExplique: Hashable, Sendable, Identifiable {
    public let fournisseur: Fournisseur
    public let paiement: Paiement
    public let motif: Motif
    public var id: Paiement.ID { paiement.id }
}

extension MoisEnCours {
    /// Les lignes de « À envoyer ».
    public var aEnvoyer: [Fournisseur] { Regroupement.ranger(fournisseurs).filter { !$0.manquants.isEmpty } }
    /// Ce que le cabinet demande pour le dossier : le Kbis, une attestation d'assurance. Ce ne sont pas des achats.
    public var documents: [Fournisseur] { aEnvoyer.filter { $0.nature == .document } }
    /// Il ne reste qu'eux : les comptes du mois, eux, sont complets.
    public var queDesDocuments: Bool {
        reste > 0 && enRoute == 0 && !questionOuverte && aEnvoyer.allSatisfy { $0.nature == .document }
    }
    /// Tout ce qui manque est daté de ce mois : seulement alors, on dit « pour décembre ».
    public var queDuMois: Bool {
        aEnvoyer.allSatisfy { $0.manquants.allSatisfy { p in p.jour.map { ($0.annee, $0.mois) == (annee, mois) } ?? false } }
    }
    /// Le mois dont parlent ses papiers : le cabinet demande parfois ceux d'un mois plus ancien. Vide s'ils sont de plusieurs mois, et aucun mois ne se dit.
    public var moisDesPapiers: Int? { Jour.moisCommun(fournisseurs.filter { $0.nature != .document }.flatMap(\.paiements).compactMap(\.jour)) }
    /// Ce que l'application demande chaque mois : les relevés de banque, et le ticket Z de la caisse.
    public var duMois: [Fournisseur] { aEnvoyer.filter(\.nature.duMois) }
    public var achats: [Fournisseur] { aEnvoyer.filter(\.nature.estAchat) }
    /// Combien de papiers manquent encore.
    public var reste: Int { fournisseurs.reduce(0) { $0 + $1.manquants.count } }
    /// Ceux qui ne viendront pas, mais dont le cabinet sait quoi faire.
    public var expliques: Int {
        fournisseurs.flatMap(\.paiements).count { $0.estExplique }
    }
    /// Les mêmes, un par un et avec ce qu'il en a dit : il les retrouve, et peut changer.
    public var sansPapier: [PaiementExplique] {
        Regroupement.ranger(fournisseurs).flatMap { f in
            f.paiements.compactMap { p in
                guard case .explique(let motif) = p.etat else { return nil }
                return PaiementExplique(fournisseur: f, paiement: p, motif: motif)
            }
        }
    }
    /// Ceux que le client a pris, et qui attendent le réseau.
    public var enRoute: Int { fournisseurs.reduce(0) { $0 + $1.enRoute } }
    public var recus: Int { max(0, attendus - reste - expliques - enRoute) }
    public var questionOuverte: Bool { question.map { $0.reponse == nil } ?? false }
    public var fini: Bool { reste == 0 && enRoute == 0 && !questionOuverte }

    /// Rien n'est encore compté : on n'en sait que la prochaine demande.
    public var vide: Bool { attendus == 0 && fini }

    public mutating func noter(_ etat: EtatPaiement?, pour paiement: Paiement.ID) {
        for i in fournisseurs.indices {
            for j in fournisseurs[i].paiements.indices where fournisseurs[i].paiements[j].id == paiement {
                fournisseurs[i].paiements[j].etat = etat
            }
        }
    }

    public mutating func confier(_ proposition: Proposition.ID, _ oui: Bool) {
        for i in propositions.indices where propositions[i].id == proposition { propositions[i].acceptee = oui }
    }
}

extension MoisEnCours {
    /// Les papiers qui viendront sans le client le mois prochain, avec ce qu'il vient de confier à l'application.
    public var sansVousBientot: Int { min(attendus, sansVous + propositions.filter(\.acceptee).reduce(0) { $0 + $1.parMois }) }
    /// Ce qu'il prend lui-même aujourd'hui, et ce qu'il lui restera à prendre.
    public var aPrendre: Int { attendus - sansVous }
    public var encoreAPrendre: Int { attendus - sansVousBientot }
}

/// La rampe sous la tête du robot : une diode par papier attendu.
public struct Rampe: Hashable, Sendable {
    public enum Diode: Hashable, Sendable { case pleine, neuve, expliquee, promise, vide }
    /// De quoi elle parle : quand le sujet change, l'une s'efface et l'autre arrive.
    public enum Sujet: Hashable, Sendable { case papiers, argent, lecture }
    public let sujet: Sujet
    public let diodes: [Diode]
    public let legende: String

    /// Au-delà, une diode vaut plusieurs papiers.
    public static let places = 40

    init(diodes: [Diode], sujet: Sujet, legende: String) {
        self.diodes = diodes
        self.sujet = sujet
        self.legende = legende
    }

    /// `neufs` : ceux qui viennent d'arriver, ils brillent.
    public init(_ m: MoisEnCours, neufs: Int = 0) {
        diodes = Self.ranger(pleins: m.recus, neufs: neufs, expliques: m.expliques, sur: m.attendus)
        sujet = .papiers
        legende = Textes.Factures.avancee(recus: m.recus, attendus: m.attendus, sansVous: m.sansVous, expliques: m.expliques)
    }

    /// Le mois prochain, si ces fournisseurs passent par l'application.
    public init(promesse m: MoisEnCours, mois: Int) {
        diodes = Self.ranger(pleins: m.sansVousBientot, neufs: m.sansVousBientot - m.sansVous, expliques: 0, sur: m.attendus)
        sujet = .papiers
        legende = Textes.Factures.promesse(mois: mois, m.sansVousBientot, sur: m.attendus)
    }

    /// Un mois incomplet garde toujours au moins une diode vide, même quand une diode vaut plusieurs papiers.
    static func ranger(pleins: Int, neufs: Int, expliques: Int, sur attendus: Int) -> [Diode] {
        guard attendus > 0 else { return [] }
        let n = min(attendus, places), part = { (x: Int) in attendus <= places ? x : x * n / attendus }
        let la = min(n, part(pleins)), neuves = min(la, attendus <= places ? neufs : neufs > 0 ? max(1, part(neufs)) : 0)
        let dites = pleins + expliques >= attendus ? n - la : min(n - la, part(expliques))
        return Array(repeating: .pleine, count: la - neuves) + Array(repeating: .neuve, count: neuves)
            + Array(repeating: .expliquee, count: dites) + Array(repeating: .vide, count: n - la - dites)
    }
}

extension Geste {
    /// Un relevé couvre l'année, un double suffit. Des factures, il les faut toutes.
    public var suffitDUn: Bool { piece != .factures || nombre <= 1 }
    /// Ni mail à envoyer, ni marche à suivre : le carburant d'une année, un chèque, on ne sait pas qui a vendu. Chaque ticket se montre à part.
    public var unParUn: Bool { genre == .fichier && corps == nil && (etapes ?? []).isEmpty }
    /// Celles que le cabinet n'a pas encore.
    public var manquent: Int { max(0, nombre - (recus ?? 0)) }
    /// Celles que le client doit encore trouver : les autres sont prises, et attendent le réseau.
    public var aTrouver: Int { max(0, manquent - (enRoute ?? 0)) }

    /// Ce que pèse ce qui manque : la somme de ces paiements, sinon la part des factures qui ne sont pas arrivées.
    public var montantManquant: Montant {
        let cherches = (paiements ?? []).filter(\.manque), sommes = cherches.compactMap(\.montant)
        if !sommes.isEmpty, sommes.count == cherches.count { return sommes.reduce(.zero, +) }
        return recus == nil || nombre < 1 ? montant : Montant(centimes: montant.centimes * manquent / nombre)
    }
}

// L'exercice ne commence pas toujours en janvier.
extension BilanEnCours {
    private var premier: Int { premierMois.map { max(1, min(12, $0)) } ?? 1 }

    /// Le dernier jour de l'exercice : celui du stock et de la caisse.
    public var dernierJour: Jour? { Jour.fin(duMois: (premier + 10) % 12 + 1, annee) }

    /// Le rang de ce jour parmi les douze mois de l'exercice, à partir de zéro. Vide s'il tombe dans un autre.
    public func rang(_ jour: Jour) -> Int? {
        let debut = premier > 1 && jour.mois >= premier ? annee - 1 : annee
        return jour.annee == debut ? (jour.mois - premier + 12) % 12 : nil
    }

    /// La première lettre de chaque mois, dans l'ordre de l'exercice.
    public var lettres: [String] { (0..<12).map { Textes.Bilan.lettres[($0 + premier - 1) % 12] } }

    /// Tant qu'il n'est pas terminé, d'autres factures arriveront.
    public func termine(_ aujourdhui: Jour) -> Bool { dernierJour.map { $0 < aujourdhui } ?? true }
}

extension BilanEnCours {
    private func estRegle(_ g: Geste) -> Bool { g.etat == .recu || g.etat == .force }

    /// Les gestes que le client n'a pas encore faits.
    public var aFaire: [Geste] { gestes.filter { $0.etat == nil } }
    /// Ceux qu'il a faits, et dont tout n'est pas encore là.
    public var demandes: [Geste] { gestes.filter { $0.etat == .demande || $0.etat == .attend || $0.etat == .lecture } }
    /// Les petits tickets ne retiennent rien, sauf quand il ne reste qu'eux à regarder.
    public var fini: Bool { gestes.allSatisfy(estRegle) && (petits == nil || !gestes.isEmpty) }

    /// Combien de factures ces gestes retrouvent, petits tickets compris.
    public var facturesManquantes: Int { aFaire.reduce(petits?.nombre ?? 0) { $0 + $1.aTrouver } }

    /// La part des dépenses de l'année qui a son papier, de 0 à 100. Cent seulement quand tout est réglé.
    public var pourcentage: Int {
        guard !fini else { return 100 }
        guard total.centimes > 0 else { return 0 }
        return min(99, max(0, Int((Double(acquis.centimes) / Double(total.centimes) * 100).rounded())))
    }

    /// Les dépenses qui ont leur papier, ou dont le client a dit qu'il n'en aurait pas.
    private var acquis: Montant {
        let manque = gestes.reduce(petits?.montant ?? .zero) { estRegle($1) ? $0 : $0 + $1.montantManquant }
        return Montant(centimes: max(0, total.centimes - manque.centimes))
    }

    public struct Troncon: Hashable, Sendable {
        public enum Genre: Hashable, Sendable { case la, demande, prochain, reste }
        public let genre: Genre
        /// Le début et la fin, de 0 à 1.
        public let debut: Double
        public let fin: Double
    }

    /// La route de l'année : ce qui est là, ce qui est demandé, le prochain geste, le reste.
    public var route: [Troncon] {
        guard total.centimes > 0 else { return [] }
        let demande = demandes.reduce(Montant.zero) { $0 + $1.montantManquant }
        var parts: [(Troncon.Genre, Montant)] = [(.la, fini ? total : acquis), (.demande, demande)]
        for (i, g) in aFaire.enumerated() { parts.append((i == 0 ? .prochain : .reste, g.montantManquant)) }
        if !fini, let petits { parts.append((.reste, petits.montant)) }
        var debut = 0.0
        return parts.compactMap { genre, m in
            guard m.centimes > 0 else { return nil }
            let fin = min(1, debut + Double(m.centimes) / Double(total.centimes))
            defer { debut = fin }
            return Troncon(genre: genre, debut: debut, fin: fin)
        }
    }

    /// Où se tient le robot : au bout de ce qui est là.
    public var avancee: Double { fini ? 1 : Double(acquis.centimes) / Double(max(1, total.centimes)) }

    public mutating func noter(_ etat: Geste.Etat?, pour geste: Geste.ID, a moment: Moment? = nil) {
        guard let i = gestes.firstIndex(where: { $0.id == geste }) else { return }
        switch etat {
        case .demande: gestes[i].demandeLe = moment
        case .recu: compter(i) { for j in $0.indices where $0[j].manque { $0[j].etat = .recu(papier: "") } }
        case .force: compter(i, sans: true) { for j in $0.indices where $0[j].etat == nil { $0[j].etat = .explique(.sansFacture) } }
        default: break
        }
        gestes[i].etat = etat
    }

    /// Ce que le client en dit. Un papier déjà là l'emporte toujours, et un mail ne fait pas oublier un fichier arrivé.
    public mutating func suivre(_ suite: Geste.Suite, pour geste: Geste.ID, a moment: Moment) {
        guard let i = gestes.firstIndex(where: { $0.id == geste }), gestes[i].etat != .recu else { return }
        switch suite {
        case .demande:
            guard gestes[i].etat != .lecture else { return }
            // Il continuait sans, et finit par écrire : ce sont ces factures-là qu'il demande.
            if gestes[i].etat == .force { suivre(.reprend, pour: geste, a: moment) }
            noter(.demande, pour: geste, a: moment)
        case .force:
            noter(.force, pour: geste)
        case .reprend:
            guard gestes[i].etat == .demande || gestes[i].etat == .force else { return }
            let sans = gestes[i].etat == .force ? (gestes[i].paiements ?? []).filter(\.estExplique) : []
            // Ce qu'il avait dit un par un reste dit, sauf s'il n'avait dit que ça.
            let dUnCoup = sans.filter { $0.etat == .explique(.sansFacture) }, reviennent = Set((dUnCoup.isEmpty ? sans : dUnCoup).map(\.id))
            compter(i) { for j in $0.indices where reviennent.contains($0[j].id) { $0[j].etat = nil } }
            gestes[i].etat = nil
            gestes[i].demandeLe = nil
        }
    }

    /// Son fichier est arrivé. Personne ne l'a encore lu : rien n'est compté.
    public mutating func ranger(_ geste: Geste.ID) {
        if let i = aSuivre(geste) { gestes[i].etat = .lecture }
    }

    /// Des papiers de plus pour ce geste. Il n'est réglé que quand le compte y est. `rang` : le mois de la facture dans l'exercice, s'il se lit.
    public mutating func ajouter(_ n: Int = 1, pour geste: Geste.ID, rang: Int? = nil, papier: Papier.ID = "", _ etat: Geste.Etat = .recu) {
        guard n > 0, let i = aSuivre(geste) else { return }
        if gestes[i].paiements != nil {
            let dit: EtatPaiement = etat == .force ? .explique(.sansFacture) : .recu(papier: papier)
            return poser(dit, sur: gestes[i].suffitDUn ? nil : n, i, rang: rang)
        }
        guard !gestes[i].suffitDUn else { return gestes[i].etat = etat }
        gestes[i].recus = min(gestes[i].nombre, (gestes[i].recus ?? 0) + n)
        if let rang, gestes[i].parMois.indices.contains(rang), gestes[i].parMois[rang] > 0 { gestes[i].parMois[rang] -= 1 }
        if gestes[i].manquent == 0 { gestes[i].etat = .recu }
    }

    /// Des papiers pris pour ce geste, qui attendent le réseau. Vide : un fichier entier, il compte pour tout.
    public mutating func retenir(_ n: Int?, pour geste: Geste.ID, envoi: Envoi.ID = "") {
        guard let i = aSuivre(geste) else { return }
        if gestes[i].paiements != nil { return poser(.attend(envoi: envoi), sur: gestes[i].suffitDUn ? nil : n, i) }
        gestes[i].enRoute = min(gestes[i].manquent, (gestes[i].enRoute ?? 0) + (n ?? gestes[i].manquent))
        if gestes[i].suffitDUn || gestes[i].aTrouver == 0 { gestes[i].etat = .attend }
    }

    private func aSuivre(_ geste: Geste.ID) -> Int? {
        gestes.firstIndex { $0.id == geste && $0.genre != .chiffres && $0.etat != .recu }
    }
}

// Quand le cabinet dit chaque paiement, le geste se compte à partir d'eux : la liste et les nombres disent toujours la même chose.
extension BilanEnCours {
    /// Les paiements d'avant ce mois, fournisseur par fournisseur. Vide quand le cabinet n'en donne que le nombre.
    public var fournisseurs: [Fournisseur] {
        gestes.compactMap { g in g.paiements.map { Fournisseur(id: g.id, nom: g.nom, nature: .facture, ou: g.ou ?? "", paiements: $0) } }
    }

    /// Un paiement de l'année avance, ou revient dans la liste.
    public mutating func marquer(_ etat: EtatPaiement?, paiement: Paiement.ID) {
        for i in gestes.indices {
            guard let j = gestes[i].paiements?.firstIndex(where: { $0.id == paiement }) else { continue }
            compter(i) { $0[j].etat = etat }
        }
    }

    /// Des papiers sans paiement précis : ceux de ce mois d'abord, puis les plus anciens. `n` vide : un seul papier répond pour tous.
    private mutating func poser(_ etat: EtatPaiement, sur n: Int?, _ i: Int, rang cherche: Int? = nil) {
        let liste = gestes[i].paiements ?? [], libres = liste.indices.filter { liste[$0].etat == nil }
        let duMois = libres.filter { j in cherche != nil && liste[j].jour.flatMap { rang($0) } == cherche }
        let choisis = Set((duMois + libres.filter { !duMois.contains($0) }).prefix(n ?? libres.count))
        compter(i) { for j in choisis { $0[j].etat = etat } }
    }

    /// Change ses paiements, puis refait ses comptes. `sans` : il continue sans tout ce qui manque.
    private mutating func compter(_ i: Int, sans: Bool = false, _ changer: (inout [Paiement]) -> Void) {
        var g = gestes[i]
        guard let avant = g.paiements else { return }
        var liste = avant
        changer(&liste)
        guard liste != avant else { return }
        // Ce qui est arrivé autrement que par cette liste garde sa place dans les comptes.
        let ailleurs = max(0, (g.recus ?? 0) - avant.count { $0.estRecu }), pesait = max(0, g.montant.centimes - Self.poids(avant, tous: g.etat == .force))
        let manquent = liste.filter(\.manque), pris = manquent.count { $0.enRoute }, arrives = ailleurs + liste.count { $0.estRecu }
        if manquent.count > pris {
            if g.etat != .demande, g.etat != .lecture { g.etat = nil }
        } else if sans || g.etat == .force, liste.contains(where: \.estExplique) {
            g.etat = .force
        } else {
            g.etat = pris > 0 ? .attend : arrives > 0 ? .recu : .force
        }
        // « Continuer sans » les garde tous dans les comptes. Dit un par un, ce qu'il n'a pas en sort.
        let tous = g.etat == .force, comptes = liste.filter { tous ? !$0.estRecu : $0.manque }
        g.paiements = liste
        g.recus = arrives > 0 ? arrives : nil
        g.enRoute = pris > 0 ? pris : nil
        g.nombre = arrives + comptes.count
        g.montant = Montant(centimes: pesait + Self.poids(liste, tous: tous))
        g.parMois = Array(repeating: 0, count: 12)
        for p in comptes { g.parMois[p.jour.flatMap { rang($0) } ?? 0] += 1 }
        gestes[i] = g
    }

    private static func poids(_ liste: [Paiement], tous: Bool) -> Int {
        liste.reduce(0) { $0 + (tous || !$1.estExplique ? $1.montant?.centimes ?? 0 : 0) }
    }
}

extension FichierLu {
    /// Deux fichiers du même fournisseur se lisent à la suite.
    public static func + (a: FichierLu, b: FichierLu) -> FichierLu {
        let sommes = [a.montant, b.montant].compactMap { $0 }, pages = [a.pages, b.pages].compactMap { $0 }
        return FichierLu(
            lues: a.lues + b.lues, deja: a.deja + b.deja.map { $0 + a.lues }, montant: sommes.isEmpty ? nil : sommes.reduce(.zero, +),
            pages: pages.isEmpty ? nil : pages.reduce(0, +)
        )
    }
}
