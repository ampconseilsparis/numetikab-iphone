import Foundation

/// La vie de la société, au-delà des papiers : son argent, son équipe, ce qu'on lui demande et ce qu'elle doit signer.
/// Seule la personne qui dirige la voit. Les salariés, eux, n'ont aucun accès.
public struct Gestion: Codable, Hashable, Sendable {
    public var societe: Societe.ID?
    public var argent: Argent?
    public var equipe: Equipe?
    public var lots: [Lot]
    public var signatures: [ASigner]

    public init(societe: Societe.ID? = nil, argent: Argent? = nil, equipe: Equipe? = nil, lots: [Lot] = [], signatures: [ASigner] = []) {
        self.societe = societe
        self.argent = argent
        self.equipe = equipe
        self.lots = lots
        self.signatures = signatures
    }
}

// MARK: L'argent

public struct Argent: Codable, Hashable, Sendable {
    public var banque: String
    public var solde: Montant
    /// Le jour de ce solde, au soir.
    public var calculeLe: Jour?
    public var aPayer: [Echeance]
    /// Ce qui partira plus tard, sans être encore une vraie ligne : il ne sert qu'à la courbe.
    public var ensuite: [Echeance]
    /// La société paie la TVA, mais on ne sait pas encore combien : elle n'est pas dans ce qui part.
    public var sansTva: Bool?
    public var aEncaisser: [Creance]
    /// Ce que rapporte d'habitude une journée, selon le mois, et la part de chaque jour, du dimanche au samedi. Vides quand on ne le sait pas.
    public var rythme: [Rythme]
    public var semaine: [Double]
    public var doublon: Doublon?
    public var bilanDuMois: BilanDuMois?
    public var clients: [Client]
    /// Les factures qu'il a demandées au cabinet.
    public var factures: [FactureDemandee]?
    public var avances: [Avance]
    /// Le taux de TVA proposé sur sa prochaine facture : celui de la dernière, sinon celui de son métier.
    public var taux: Int?
    /// Ce que rapporte un kilomètre avec sa voiture, en millièmes d'euro.
    public var bareme: Int
    /// Les kilomètres d'un aller-retour. Vide : le client les écrit.
    public var trajet: Int?
}

/// Une facture demandée au cabinet, et où elle en est.
public struct FactureDemandee: Codable, Hashable, Sendable, Identifiable {
    public enum Etat: String, Codable, Hashable, Sendable { case demandee, faite }
    public var id: String
    public var client: String
    public var objet: String
    public var montant: Montant
    public var etat: Etat
    public var le: Jour
}

public struct Echeance: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var jour: Jour
    public var nom: String
    public var sous: String
    public var montant: Montant
    /// D'où vient la somme, ligne par ligne.
    public var calcul: [LigneCalcul]?
    public var note: String?
    /// La TVA, d'après ses déclarations. L'iPhone le prévient la veille.
    public var tva: Bool?
    /// La somme des derniers mois, en attendant la vraie.
    public var estime: Bool?
}

extension Argent {
    /// La prochaine TVA à payer, quand on sait la dire.
    public var prochaineTva: Echeance? { (aPayer + ensuite).first { $0.tva == true } }
}

public struct LigneCalcul: Codable, Hashable, Sendable {
    public var nom: String
    public var montant: Montant
}

/// Une des factures qu'un même client doit.
public struct FactureDue: Codable, Hashable, Sendable {
    public var objet: String
    public var montant: Montant
    public var avant: Jour
}

/// Ce qu'un client doit : une seule ligne, même pour plusieurs factures.
public struct Creance: Codable, Hashable, Sendable, Identifiable {
    private enum CodingKeys: String, CodingKey { case id, client, mail, objet, montant, avant, relance, factures }

    public var id: String
    public var client: String
    public var mail: String?
    public var objet: String
    public var montant: Montant
    /// Pour plusieurs factures, le jour de la plus ancienne.
    public var avant: Jour
    public var relance: Bool?
    /// Leur détail, quand il y en a plusieurs. Les plus anciennes seulement, s'il y en a beaucoup.
    public var factures: [FactureDue]?
}

extension Creance {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        client = try c.decode(String.self, forKey: .client)
        mail = try c.decodeIfPresent(String.self, forKey: .mail)
        objet = try c.decode(String.self, forKey: .objet)
        montant = try c.decode(Montant.self, forKey: .montant)
        avant = try c.decode(Jour.self, forKey: .avant)
        factures = try c.decodeIfPresent([FactureDue].self, forKey: .factures)
        // Le cabinet écrit quand il a été relancé. Ce que l'iPhone gardait n'est qu'un oui.
        if let oui = try? c.decodeIfPresent(Bool.self, forKey: .relance) {
            relance = oui
        } else {
            relance = try c.decodeIfPresent(String.self, forKey: .relance).map { _ in true }
        }
    }
}

public struct Rythme: Codable, Hashable, Sendable {
    /// Jusqu'à combien de jours d'ici.
    public var jours: Int
    public var euros: Double
}

/// Une somme prise deux fois.
public struct Doublon: Codable, Hashable, Sendable, Identifiable {
    public enum Suite: String, Codable, Hashable, Sendable { case normal, reclame }
    public var id: String
    public var nom: String
    public var montant: Montant
    public var jour: Jour
    public var suite: Suite?
}

/// Sur 100 € de ventes, où va l'argent. Un mois se montre seulement quand tous ses papiers sont là.
public struct BilanDuMois: Codable, Hashable, Sendable {
    public var annee: Int
    public var mois: Int
    public var parts: [Part]
    public var hausses: [Hausse]
    /// Avec qui on compare : « les autres pizzerias du cabinet ».
    public var autres: String
}

public struct Part: Codable, Hashable, Sendable, Identifiable {
    public var nom: String
    public var vous: Int
    public var autres: Int
    /// Ce qui reste à la personne qui dirige.
    public var reste: Bool?
    public var id: String { nom }
}

public struct Hausse: Codable, Hashable, Sendable, Identifiable {
    public var nom: String
    public var detail: String
    public var pourcent: Int
    public var id: String { nom }
}

public struct Client: Codable, Hashable, Sendable, Identifiable {
    public var nom: String
    /// Vide tant que personne ne l'a donnée : la comptabilité ne la connaît pas.
    public var mail: String?
    public var id: String { nom }

    public init(nom: String, mail: String? = nil) {
        self.nom = nom
        self.mail = mail
    }
}

/// Une dépense de la société, payée avec son argent à soi.
public struct Avance: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var nom: String
    public var sous: String
    public var montant: Montant
    /// Un trajet en voiture : combien de kilomètres.
    public var kilometres: Int?
    public var remboursee: Bool?

    public init(id: String, nom: String, sous: String, montant: Montant, kilometres: Int? = nil) {
        self.id = id
        self.nom = nom
        self.sous = sous
        self.montant = montant
        self.kilometres = kilometres
    }
}

/// Une facture préparée dans l'application. Le cabinet lui donne son numéro et la fait vraiment.
public struct FactureFaite: Codable, Hashable, Sendable {
    public var id: String
    public var client: Client
    public var objet: String
    /// Ce que le client paiera, TVA comprise.
    public var montant: Montant
    /// En dixièmes de pour cent : 55, 100, 200.
    public var taux: Int
    public var avant: Jour

    public init(id: String, client: Client, objet: String, montant: Montant, taux: Int, avant: Jour) {
        self.id = id
        self.client = client
        self.objet = objet
        self.montant = montant
        self.taux = taux
        self.avant = avant
    }

    public static let lesTaux = [55, 100, 200]
    public var horsTaxe: Montant { Montant(centimes: Int((Double(montant.centimes) * 1000 / Double(1000 + taux)).rounded())) }
    public var tva: Montant { Montant(centimes: montant.centimes - horsTaxe.centimes) }
}

// MARK: L'équipe

public struct Equipe: Codable, Hashable, Sendable {
    public var annee: Int
    public var mois: Int
    public var salaries: [Salarie]
    /// Les heures du mois sont chez le cabinet.
    public var envoyees: Moment?
    /// Le mois des derniers bulletins prêts.
    public var bulletins: Int
    public var embauches: [Embauche]
}

public struct Salarie: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var prenom: String
    public var nom: String
    public var poste: String
    /// Ses heures habituelles dans le mois, en centièmes : 15167 pour 151,67 h.
    public var heures: Int
    /// En plus, ou en moins, ce mois-ci, en heures entières.
    public var ecart: Int?
    /// Les jours de congé qu'il lui reste.
    public var conges: Int
    public var absences: [Absence]

    public var entier: String { prenom + " " + nom }
    public var initiales: String { String(prenom.prefix(1) + nom.prefix(1)) }
}

/// Notée par la personne qui dirige : un congé, un arrêt, une absence.
public struct Absence: Codable, Hashable, Sendable, Identifiable {
    public enum Genre: String, Codable, Hashable, Sendable, CaseIterable { case conge, arret, autre }
    public var genre: Genre
    public var du: Jour
    public var au: Jour
    public var id: String { "\(genre.rawValue) \(du) \(au)" }

    public init(genre: Genre, du: Jour, au: Jour) {
        self.genre = genre
        self.du = min(du, au)
        self.au = max(du, au)
    }

    /// Les jours de congé se comptent du lundi au samedi.
    public var ouvrables: Int {
        guard au.depuis(du) < 370 else { return 0 }
        return (0...au.depuis(du)).count { du.plus($0).jourDeSemaine != 7 }
    }
}

public struct Embauche: Codable, Hashable, Sendable, Identifiable {
    public enum Contrat: String, Codable, Hashable, Sendable, CaseIterable { case cdi, cdd, extra }
    public var id: String
    public var nom: String
    public var poste: String
    public var contrat: Contrat
    public var debut: Moment
    /// Ce que la personne reçoit chaque mois.
    public var net: Montant

    public init(id: String, nom: String, poste: String, contrat: Contrat, debut: Moment, net: Montant) {
        self.id = id
        self.nom = nom
        self.poste = poste
        self.contrat = contrat
        self.debut = debut
        self.net = net
    }
}

// MARK: Ce qu'on lui demande

/// Les papiers que demande une banque, un client, un propriétaire : déjà réunis.
public struct Lot: Codable, Hashable, Sendable, Identifiable {
    public enum Qui: String, Codable, Hashable, Sendable { case banque, client, proprietaire, salarie }
    public var id: String
    public var qui: Qui
    /// « Pour le prêt du nouveau four »
    public var sous: String
    public var pieces: [PieceDuLot]

    public var pretes: Int { pieces.count { $0.etat == .prete } }
}

public struct PieceDuLot: Codable, Hashable, Sendable, Identifiable {
    public enum Etat: String, Codable, Hashable, Sendable {
        case prete
        /// Le cabinet la termine.
        case cabinet
        /// Le client la prend en photo.
        case photo
        /// Elle a vieilli, ou elle manque : le client la demande au cabinet.
        case aDemander = "a_demander"
    }
    public var id: String
    public var nom: String
    public var sous: String
    public var etat: Etat
    /// Le document déjà rangé, s'il existe.
    public var document: DocumentClient.ID?
    /// Pour celle qui est à demander : la phrase qui part au cabinet.
    public var demande: String?
}

/// Un document à signer. La signature passe par le service de signature du cabinet, qui garde l'original et sa preuve.
public struct ASigner: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var nom: String
    public var de: String
    public var signeLe: Moment?
    /// Ce qu'il en avait déjà lu, sur ce téléphone ou un autre : les pages, comptées depuis un.
    public var pagesVues: [Int]?
    public var pages: Int?
}

// MARK: Tenir à jour

extension Gestion {
    /// Une réponse du client. Celles qui parlent des papiers ne changent rien ici.
    public mutating func appliquer(_ r: Reponse) {
        switch r.quoi {
        case .doublon(let id, let suite):
            if argent?.doublon?.id == id { argent?.doublon?.suite = suite }
        case .relance(let id):
            if let i = argent?.aEncaisser.firstIndex(where: { $0.id == id }) { argent?.aEncaisser[i].relance = true }
        case .facture(let f):
            guard let deja = argent.map({ $0.factures ?? [] }), !deja.contains(where: { $0.id == f.id }) else { return }
            argent?.factures = [FactureDemandee(id: f.id, client: f.client.nom, objet: f.objet, montant: f.montant, etat: .demandee, le: r.le.jour)] + deja
            if let i = argent?.clients.firstIndex(where: { $0.nom == f.client.nom }) {
                if let mail = f.client.mail { argent?.clients[i].mail = mail }
            } else {
                argent?.clients.append(f.client)
            }
        case .avance(let a):
            if argent?.avances.contains(where: { $0.id == a.id }) == false { argent?.avances.append(a) }
        case .rembourse(let ids):
            for id in ids {
                if let i = argent?.avances.firstIndex(where: { $0.id == id }) { argent?.avances[i].remboursee = true }
            }
        case .heures(let id, let ecart):
            noter(id) { $0.ecart = ecart == 0 ? nil : ecart }
        case .absence(let id, let a):
            noter(id) { if !$0.absences.contains(a) { $0.absences.append(a) } }
        case .sansAbsence(let id, let a):
            noter(id) { $0.absences.removeAll { $0 == a } }
        case .envoieHeures:
            equipe?.envoyees = r.le
        case .embauche(let e):
            if equipe?.embauches.contains(where: { $0.id == e.id }) == false { equipe?.embauches.append(e) }
        case .signe(let id, _, _):
            if let i = signatures.firstIndex(where: { $0.id == id }), signatures[i].signeLe == nil { signatures[i].signeLe = r.le }
        case .explique, .reprend, .question, .confie, .geste, .chiffres, .sansPetits, .message, .rappel:
            break
        }
    }

    private mutating func noter(_ salarie: Salarie.ID, _ changer: (inout Salarie) -> Void) {
        guard let i = equipe?.salaries.firstIndex(where: { $0.id == salarie }), var s = equipe?.salaries[i] else { return }
        changer(&s)
        equipe?.salaries[i] = s
        // Une correction après l'envoi repart : le cabinet doit la voir.
        equipe?.envoyees = nil
    }
}
