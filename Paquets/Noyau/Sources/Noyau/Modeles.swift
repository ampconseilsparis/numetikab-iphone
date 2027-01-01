// Ce que le serveur envoie. `Exemples/contrat-v1` contient une réponse type par route :
// les essais relisent ces fichiers, l'application et le serveur ne peuvent donc pas diverger sans que ça se voie.

public struct Accueil: Codable, Hashable, Sendable {
    public var personne: Personne
    public var cabinet: Cabinet
    public var societes: [Societe]
    /// La dernière fois que le cabinet a refait la liste de ce qui manque.
    public var verifie: Moment
    public var rappel: Rappel
    /// Le cabinet sait joindre cet iPhone : c'est lui qui envoie les rappels. Sinon, l'iPhone les pose lui-même.
    public var previent: Bool?
    /// Le jour où cet iPhone est entré pour la première fois.
    public var ouvertLe: Jour?
}

public struct Personne: Codable, Hashable, Sendable {
    public var prenom: String
    public var nom: String
    /// L'année où le cabinet a commencé à suivre la société.
    public var depuis: Int?

    public var entier: String { prenom + " " + nom }
}

public struct Cabinet: Codable, Hashable, Sendable {
    public var nom: String
    /// Le prénom de la personne qui suit le dossier : c'est aussi le nom de la troisième rubrique.
    public var collaborateur: String
}

public struct Societe: Codable, Hashable, Sendable, Identifiable {
    public enum Droits: String, Codable, Hashable, Sendable {
        case tout
        /// Pour une personne qui photographie les tickets : elle ne voit aucun document.
        case factures
    }

    /// La société d'exemple. Elle vit dans l'application : aucun cabinet ne la connaît.
    public static let exemple: ID = "pizza-soleil"

    public var id: String
    public var nom: String
    public var adressePapiers: String
    public var droits: Droits
}

public enum Rappel: String, Codable, Hashable, Sendable, CaseIterable {
    case lundi, dimanche, mensuel, jamais

    /// L'heure du message, en dehors du service. Vide pour qui n'en veut pas.
    public var heure: Int? {
        switch self {
        case .lundi, .mensuel: 15
        case .dimanche: 20
        case .jamais: nil
        }
    }
}

/// Un moment à l'heure de Paris, tel qu'il s'affiche : « 2027-01-13T14:02 ».
public struct Moment: Hashable, Comparable, Sendable {
    public var jour: Jour
    public var heure: Int
    public var minute: Int

    public init(jour: Jour, heure: Int, minute: Int) {
        self.jour = jour
        self.heure = heure
        self.minute = minute
    }

    public static func < (a: Moment, b: Moment) -> Bool { a.rang < b.rang }
    var rang: Int { (jour.rang * 24 + heure) * 60 + minute }

    /// « 14 h 02 », ou « 9 h » quand l'heure est ronde.
    public var horloge: String {
        let h = String(heure) + Typo.fixe + "h"
        return minute == 0 ? h : h + Typo.fixe + (minute < 10 ? "0" : "") + String(minute)
    }
}

extension Moment: Codable {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        let texte = try c.decode(String.self), p = texte.split(separator: "T")
        let h = p.count == 2 ? p[1].split(separator: ":").compactMap { Int($0) } : []
        let j = p.first.map { $0.split(separator: "-").compactMap { Int($0) } } ?? []
        guard texte.count == 16, j.count == 3, h.count == 2, let jour = Jour(annee: j[0], mois: j[1], jour: j[2]),
              (0..<24).contains(h[0]), (0..<60).contains(h[1]) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "« \(texte) » n'est pas un moment")
        }
        self.init(jour: jour, heure: h[0], minute: h[1])
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        let deux = { (n: Int) in (n < 10 ? "0" : "") + String(n) }
        try c.encode("\(jour.annee)-\(deux(jour.mois))-\(deux(jour.jour))T\(deux(heure)):\(deux(minute))")
    }
}

// MARK: Ce qui manque

public struct Manque: Codable, Hashable, Sendable {
    /// De quelle société on parle : une liste arrivée pour une autre ne s'affiche pas.
    public var societe: Societe.ID?
    public var mois: MoisEnCours?
    public var bilan: BilanEnCours?
    /// Ses achats n'ont encore jamais été lus : une liste vide ne veut pas dire que tout est arrivé.
    public var enPreparation: Bool?

    public init(societe: Societe.ID? = nil, mois: MoisEnCours? = nil, bilan: BilanEnCours? = nil, enPreparation: Bool? = nil) {
        self.societe = societe
        self.mois = mois
        self.bilan = bilan
        self.enPreparation = enPreparation
    }
}

public enum Nature: String, Codable, Hashable, Sendable {
    case facture, ticket, releve, devis, courrier
    /// Le ticket du terminal de carte : il prouve le paiement, pas l'achat.
    case ticketCarte = "ticket_carte"
    /// Le total de la caisse, pour tout un mois ou pour un seul soir.
    case ticketZ = "ticket_z"
    /// Un papier du dossier que le cabinet demande : le Kbis, une attestation d'assurance. Aucun paiement ne l'attend.
    /// Envoyé depuis une autre application, sans état : le cabinet n'a pas encore dit ce que c'est.
    case document

    public var estFeminin: Bool { self == .facture }
    /// Il couvre tout un mois, sans paiement en face : l'application le demande chaque mois.
    public var duMois: Bool { self == .releve || self == .ticketZ }
    /// Une dépense, avec son paiement en face : elle se rapproche.
    public var estAchat: Bool { !duMois && self != .document }
}

/// Les papiers du mois, pour la TVA.
public struct MoisEnCours: Codable, Hashable, Sendable {
    public var annee: Int
    public var mois: Int
    /// Combien de papiers fait un mois complet, et combien sont venus sans le client.
    public var attendus: Int
    public var sansVous: Int
    public var tvaLe: Jour?
    /// Le jour où l'application demandera les relevés et les tickets Z du mois suivant, et combien. Sans nombre, autant que ce mois-ci.
    public var prochaineDemande: Jour?
    public var prochainsReleves: Int?
    public var prochainesCaisses: Int?
    public var fournisseurs: [Fournisseur]
    public var question: Question?
    public var sources: [Arrivage]
    public var propositions: [Proposition]
}

/// Une ligne de la liste : tout ce qui manque chez un même fournisseur.
public struct Fournisseur: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var nom: String
    public var nature: Nature
    /// Où trouver le papier, en une phrase.
    public var ou: String
    /// Ce que le cabinet dit quand il le redemande. Une ligne par paiement, s'il y en a plusieurs.
    public var mot: String?
    public var paiements: [Paiement]
}

public struct Paiement: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    /// Pour un relevé de banque ou un ticket Z : le dernier jour du mois qu'il couvre.
    public var jour: Jour?
    public var montant: Montant?
    /// « par carte », « par virement »
    public var moyen: String?
    public var etat: EtatPaiement?
}

public enum EtatPaiement: Hashable, Sendable {
    /// Gardé sur l'iPhone, il partira avec le réseau. Le cabinet n'écrit jamais cet état.
    case attend(envoi: Envoi.ID)
    case recu(papier: Papier.ID)
    case explique(Motif)
}

extension EtatPaiement: Codable {
    enum Cles: String, CodingKey { case attend, papier, motif }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Cles.self)
        if let papier = try c.decodeIfPresent(String.self, forKey: .papier) {
            self = .recu(papier: papier)
        } else if let envoi = try c.decodeIfPresent(String.self, forKey: .attend) {
            self = .attend(envoi: envoi)
        } else {
            self = .explique(try c.decode(Motif.self, forKey: .motif))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Cles.self)
        switch self {
        case .attend(let envoi): try c.encode(envoi, forKey: .attend)
        case .recu(let papier): try c.encode(papier, forKey: .papier)
        case .explique(let motif): try c.encode(motif, forKey: .motif)
        }
    }
}

/// Ce que le client répond quand il n'a pas le papier.
public enum Motif: String, Codable, Hashable, Sendable, CaseIterable {
    case dejaEnvoyee = "deja_envoyee"
    case perdue
    case personnelle
    case remboursement
    case inconnue
    case sansFacture = "sans_facture"
    // Pour le ticket Z de la caisse, et pour un document demandé
    case ouTrouver = "ou_trouver"
    case tousLesJours = "tous_les_jours"
    case sansCaisse = "sans_caisse"
    case sansTicketZ = "sans_ticket_z"

    /// Les réponses proposées, dans l'ordre où elles se présentent le plus souvent. Un relevé de banque est obligatoire : aucune.
    public static func proposes(pour nature: Nature) -> [Motif] {
        switch nature {
        case .releve: []
        case .ticketZ: [.dejaEnvoyee, .ouTrouver, .tousLesJours, .sansCaisse, .sansTicketZ]
        case .document: [.dejaEnvoyee, .ouTrouver, .sansFacture]
        default: [.dejaEnvoyee, .perdue, .personnelle, .remboursement, .inconnue, .sansFacture]
        }
    }

    /// Une réponse qui se paie : elle demande d'avoir lu l'avertissement.
    public var passeOutre: Bool { [.sansFacture, .sansTicketZ].contains(self) }
}

/// Un paiement que le cabinet ne sait pas classer.
public struct Question: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var texte: String
    /// Le même paiement en deux mots, une fois la réponse donnée.
    public var court: String
    public var choix: [String]
    public var reponse: String?
}

/// Des papiers venus tout seuls : facture électronique, boîte mail, caisse.
public struct Arrivage: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var nom: String
    public var sous: String
    public var nombre: Int
}

/// Un fournisseur dont l'application peut s'occuper, si le client le veut.
public struct Proposition: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var nom: String
    public var sous: String
    public var parMois: Int
    public var acceptee: Bool
}

// MARK: Le bilan

public struct BilanEnCours: Codable, Hashable, Sendable {
    /// L'exercice suivant, qui arrivera tout seul quand celui-ci sera fini.
    public struct Puis: Codable, Hashable, Sendable {
        public var annee: Int
        public var nombre: Int
    }

    /// Celle où l'exercice se termine.
    public var annee: Int
    /// Le premier mois de l'exercice, de 1 à 12. Vide : janvier.
    public var premierMois: Int?
    /// Toutes les dépenses de l'année, avec ou sans facture.
    public var total: Montant
    public var gestes: [Geste]
    public var petits: PetitsTickets?
    /// Ce que valaient le stock et la caisse un an plus tôt.
    public var stockPrecedent: Montant?
    public var caissePrecedente: Montant?
    public var puis: Puis?
}

public struct PetitsTickets: Codable, Hashable, Sendable {
    public var nombre: Int
    public var montant: Montant
}

/// Un geste qui règle d'un coup toute l'année d'un fournisseur.
public struct Geste: Codable, Hashable, Sendable, Identifiable {
    public enum Genre: String, Codable, Hashable, Sendable { case mail, fichier, chiffres }
    public enum Etat: String, Codable, Hashable, Sendable {
        /// Tout est pris, mais attend le réseau. Le cabinet n'écrit jamais cet état.
        case attend
        case demande
        /// Le fichier est chez le cabinet, qui range ses factures une par une.
        case lecture
        case recu, force
    }
    /// Ce que le client en dit : le mail est parti, il continue sans, ou il revient sur l'un des deux.
    public enum Suite: String, Codable, Hashable, Sendable { case demande, force, reprend }
    /// Ce qu'on attend : le mot juste pour en parler.
    public enum Piece: String, Codable, Hashable, Sendable { case releve, factures, facture, echeancier, chiffres }

    public var id: String
    public var nom: String
    /// Le même, au milieu d'une phrase : « le loyer ».
    public var enPhrase: String?
    public var genre: Genre
    public var piece: Piece
    public var nombre: Int
    /// Combien sont déjà arrivées, quand le client les envoie une par une.
    public var recus: Int?
    /// Combien sont prises, et attendent le réseau. Le cabinet n'écrit jamais ce nombre.
    public var enRoute: Int?
    public var montant: Montant
    /// Du premier au dernier mois de l'exercice.
    public var parMois: [Int]
    public var jour: Jour?
    public var destinataire: String?
    /// Son adresse, quand le cabinet la connaît.
    public var mail: String?
    public var objet: String?
    public var corps: String?
    public var etapes: [String]?
    /// Où trouver une de ses factures, en une phrase.
    public var ou: String?
    public var ensuite: String?
    public var etat: Etat?
    public var demandeLe: Moment?
    /// Ceux dont la facture manque, un par un, du plus ancien au plus récent. Vide quand le cabinet n'en donne que le nombre.
    public var paiements: [Paiement]?
}

// MARK: Les papiers reçus

public struct Papier: Codable, Hashable, Sendable, Identifiable {
    public enum Origine: String, Codable, Hashable, Sendable { case photo, mail, fichier, partage, electronique, site, caisse, vous }
    public enum Sens: String, Codable, Hashable, Sendable { case achat, vente }

    public var id: String
    public var fournisseur: String
    public var nature: Nature
    /// Le début de la période, pour un relevé ou un ticket Z. `jour` en est la fin.
    public var debut: Jour?
    public var jour: Jour
    public var montant: Montant?
    public var tva: Montant?
    public var numero: String?
    public var origine: Origine
    public var sens: Sens
    /// Un mot par étape franchie : l'heure, le jour, ou l'endroit où il est rangé.
    public var suivi: [Suivi]
    /// Le jour où il sera payé, tant que ce n'est pas fait.
    public var prevuLe: Jour?
    public var comptee: String?
    public var reglement: String?
    /// « Prélevée », « Encaissée » : le mot qui va avec `reglement`.
    public var reglementNom: String?
    /// Un état qui l'emporte sur l'étape : « À encaisser ».
    public var etat: String?
    /// Ce que dit le robot quand on ouvre ce papier.
    public var dit: Parole?
    /// La photo ou le fichier d'où le cabinet l'a tiré, quand il y en avait plusieurs dedans. Lui ne se montre plus.
    public var parent: Papier.ID?

    public var etape: Etape { Etape(rawValue: suivi.count) ?? .recue }
    /// Le cabinet n'arrive pas à le lire : il en attend une autre photo.
    public var aReprendre: Bool { etat == "À reprendre" }
    /// Le jour où le cabinet l'a reçu.
    public var arrivee: Jour { suivi.first?.quand?.jour ?? jour }

    public init(
        id: String, fournisseur: String, nature: Nature, debut: Jour? = nil, jour: Jour, montant: Montant? = nil, tva: Montant? = nil, numero: String? = nil, origine: Origine,
        sens: Sens = .achat, suivi: [Suivi], prevuLe: Jour? = nil, comptee: String? = nil, reglement: String? = nil, reglementNom: String? = nil, etat: String? = nil, dit: Parole? = nil,
        parent: Papier.ID? = nil
    ) {
        self.id = id
        self.fournisseur = fournisseur
        self.nature = nature
        self.debut = debut
        self.jour = jour
        self.montant = montant
        self.tva = tva
        self.numero = numero
        self.origine = origine
        self.sens = sens
        self.suivi = suivi
        self.prevuLe = prevuLe
        self.comptee = comptee
        self.reglement = reglement
        self.reglementNom = reglementNom
        self.etat = etat
        self.dit = dit
        self.parent = parent
    }
}

public enum Etape: Int, Codable, Hashable, Sendable, CaseIterable, Comparable {
    case recue = 1, rangee, saisie, rapprochee
    public static func < (a: Etape, b: Etape) -> Bool { a.rawValue < b.rawValue }
}

public struct Suivi: Codable, Hashable, Sendable {
    public var quand: Moment?
    /// Pour « rangée » : dans quel dossier.
    public var lieu: String?

    public init(quand: Moment? = nil, lieu: String? = nil) {
        self.quand = quand
        self.lieu = lieu
    }
}

/// Ce que donne « Je l'ai déjà envoyée » : l'endroit où elle était, ou une explication.
public struct Recherche: Codable, Hashable, Sendable {
    public var trouve: String?
    public var dit: String?

    public init(trouve: String? = nil, dit: String? = nil) {
        self.trouve = trouve
        self.dit = dit
    }
}

/// Un fichier qui contient toute une année de factures.
public struct FichierLu: Codable, Hashable, Sendable {
    /// Zéro : il est arrivé, mais personne ne l'a encore lu.
    public var lues: Int
    /// Les rangs, à partir de zéro, de celles que le cabinet avait déjà.
    public var deja: [Int]
    /// Ce que pèsent celles qui manquaient.
    public var montant: Montant?
    public var pages: Int?

    public init(lues: Int, deja: [Int] = [], montant: Montant? = nil, pages: Int? = nil) {
        self.lues = lues
        self.deja = deja
        self.montant = montant
        self.pages = pages
    }

    public var nouvelles: Int { lues - deja.count }
}

// MARK: Les documents

public struct Documents: Codable, Hashable, Sendable {
    public var rayons: [Rayon]
    public var documents: [DocumentClient]

    public init(rayons: [Rayon], documents: [DocumentClient]) {
        self.rayons = rayons
        self.documents = documents
    }
}

public struct Rayon: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var nom: String
    public var sous: String
}

public struct DocumentClient: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var nom: String
    public var sous: String
    public var rayon: String
    /// Redemandé tout seul avant de périmer : il figure dans « Toujours prêts ».
    public var pret: Bool
    /// L'original est là : c'est lui qui s'ouvre et qui se partage.
    public var fichier: Bool?
    public var lignes: [LigneDocument]
    public var dit: Parole
}

public struct LigneDocument: Codable, Hashable, Sendable {
    public var nom: String
    public var valeur: String
}

// MARK: Les questions

public struct Conversation: Codable, Hashable, Sendable {
    public var messages: [Message]
    /// Des questions toutes prêtes, à toucher.
    public var idees: [String]
    /// Les réponses qu'il n'a pas encore vues.
    public var nonLus: Int?

    public init(messages: [Message] = [], idees: [String] = [], nonLus: Int? = nil) {
        self.messages = messages
        self.idees = idees
        self.nonLus = nonLus
    }
}

public struct Message: Codable, Hashable, Sendable, Identifiable {
    public enum Auteur: String, Codable, Hashable, Sendable { case client, robot, cabinet }

    public var id: String
    public var auteur: Auteur
    public var texte: String
    public var detail: String?
    /// D'où vient la réponse : « Vu sur votre bail, article 3 ».
    public var source: String?
    public var courrier: Courrier?

    public init(id: String, auteur: Auteur, texte: String, detail: String? = nil, source: String? = nil, courrier: Courrier? = nil) {
        self.id = id
        self.auteur = auteur
        self.texte = texte
        self.detail = detail
        self.source = source
        self.courrier = courrier
    }
}

/// Un courrier photographié, et ce que le cabinet en a compris.
public struct Courrier: Codable, Hashable, Sendable {
    public var expediteur: String
    public var objet: String
    public var jour: Jour
    public var sujet: String
    public var montant: Montant?
    public var points: [PointCompris]
    public var dit: Parole
}

public struct PointCompris: Codable, Hashable, Sendable {
    public var titre: String
    public var detail: String
    public var montant: Montant?
}
