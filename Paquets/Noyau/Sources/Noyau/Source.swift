import Foundation

/// D'où viennent les données : le serveur du cabinet, ou la société d'exemple.
public protocol Source: Sendable {
    func accueil() async throws -> Accueil
    /// La même personne peut avoir plusieurs sociétés : tout ce qui suit parle de celle-ci.
    func choisir(_ societe: Societe.ID) async
    func manque() async throws -> Manque
    func papiers() async throws -> [Papier]
    func documents() async throws -> Documents
    func conversation() async throws -> Conversation
    /// Son argent, son équipe, ce qu'elle doit signer. Vide pour qui ne fait qu'envoyer des factures.
    func gestion() async throws -> Gestion

    /// L'original d'un papier ou d'un document, tel que le cabinet le garde. Lève `PasPris` quand il n'y en a pas.
    func original(_ piece: PieceRangee) async throws -> Data

    /// Le document à signer, en entier : un PDF. Une fois signé, l'original avec sa preuve.
    func contenu(_ document: ASigner.ID) async throws -> Data

    /// Les pages qu'il a vues jusqu'en bas, comptées depuis zéro. Rend vrai quand le cabinet a la preuve que tout est lu.
    func lues(_ document: ASigner.ID, _ pages: Set<Int>) async throws -> Bool
    /// La page du service de signature, pour lui seul. Le cabinet la refuse tant que tout n'est pas lu. Vide : il signe dans l'application.
    func pageOuSigner(_ document: ASigner.ID) async throws -> URL?

    /// Envoie un papier, un courrier, ou le fichier de toute une année. `envoi` est l'empreinte de l'original : s'il arrive deux fois,
    /// parce que la réponse s'est perdue, il ne compte qu'une fois. Lève `Envoi.Refus` quand il est inutile de réessayer.
    func deposer(_ envoi: Envoi.ID, _ depot: Depot) async throws -> Recu
    /// La suite de son trajet, jusqu'au paiement retrouvé.
    func suivre(_ papier: Papier.ID) async -> AsyncStream<Papier>
    /// Ce qui change chez le cabinet pendant que l'application est ouverte : une réponse arrivée, une liste refaite.
    func nouvelles() async -> AsyncStream<Nouvelle>
    /// « Je l'ai déjà envoyée » : le cabinet cherche dans tout ce qu'il a reçu.
    func chercher(_ paiement: Paiement.ID) async throws -> Recherche
    /// Lève `PasPris` quand il est inutile de la redire.
    func repondre(_ reponse: Reponse) async throws
    /// Rend ce que dit le robot en attendant : un message sans texte. La réponse arrive plus tard, par `nouvelles` : le robot la prépare, et
    /// la personne qui suit le dossier la relit avant qu'elle parte. `id` : envoyée deux fois, la même question ne compte qu'une fois.
    func demander(_ question: String, id: Message.ID) async throws -> Message
    /// Il a vu ce message du cabinet, et tous ceux d'avant.
    func lue(_ message: Message.ID) async throws

    /// Où écrire à cet iPhone. L'application le redonne à chaque ouverture ; le cabinet l'oublie quand l'accès se ferme.
    func joindre(_ iphone: AdresseIphone) async throws

    func envoyerCode(_ mail: String) async throws
    func entrer(_ mail: String, code: String) async throws(Refus)
    func fermerAcces(partout: Bool) async throws
    /// Le cabinet a fermé l'accès : ce que cet iPhone gardait pour y entrer s'efface.
    func oublier() async
}

/// Ce que le cabinet garde, et qui s'ouvre en entier.
public enum PieceRangee: Hashable, Sendable {
    case document(DocumentClient.ID)
    case papier(Papier.ID)
}

/// Ce qui vient de changer chez le cabinet, et pour quelle société.
public enum Nouvelle: Hashable, Sendable {
    case manque(Manque)
    case papiers([Papier], societe: Societe.ID?)
    case conversation(Conversation, societe: Societe.ID?)
    /// Le cabinet vient de fermer l'accès de cet iPhone.
    case fermee
}

/// Le cabinet a fermé l'accès de cet iPhone : rien de ce qu'il gardait ne doit y rester.
public struct AccesFerme: Error, Hashable, Sendable {
    public init() {}
}

/// Le cabinet ne prend pas cette réponse, et ne la prendra pas davantage plus tard.
public struct PasPris: Error, Hashable, Sendable {
    public init() {}
}

public enum Refus: Error, Hashable, Sendable {
    case mauvaisCode(reste: Int)
    case codePerime
    case tropDEssais
    /// Cet iPhone n'a pas de code : n'importe qui pourrait ouvrir l'application.
    case sansCode
    case horsLigne
}

/// Un papier prêt à partir : l'original tel qu'il a été pris, et ce que le téléphone en a compris.
public struct Depot: Codable, Hashable, Sendable {
    public enum Genre: String, Codable, Hashable, Sendable {
        case papier
        /// Une lettre : le cabinet l'explique, et y répond s'il le faut.
        case courrier
        /// Un seul fichier pour toute l'année d'un fournisseur.
        case annee
        /// Venu d'une autre application, sans rien demander au client : le cabinet regarde ce que c'est, et le range.
        case aTrier = "a_trier"
    }

    /// L'original voyage à part de sa fiche : il pèse lourd.
    public var fichier = Data()
    public var genre: Genre
    public var lecture: Lecture
    public var origine: Papier.Origine
    public var societe: Societe.ID?
    /// Le paiement, ou le geste de l'année, auquel il répond.
    public var paiement: Paiement.ID?
    public var geste: Geste.ID?
    /// Le nom que le fichier portait dans l'autre application : il aide à le trier.
    public var nom: String?

    private enum CodingKeys: String, CodingKey { case genre, lecture, origine, societe, paiement, geste, nom }

    public init(
        fichier: Data = Data(), genre: Genre = .papier, lecture: Lecture, origine: Papier.Origine = .photo, societe: Societe.ID? = nil,
        paiement: Paiement.ID? = nil, geste: Geste.ID? = nil, nom: String? = nil
    ) {
        self.fichier = fichier
        self.genre = genre
        self.lecture = lecture
        self.origine = origine
        self.societe = societe
        self.paiement = paiement
        self.geste = geste
        self.nom = nom
    }
}

/// Ce que le cabinet répond tout de suite à un envoi : où il est rangé, ce qu'il a compris, ce qu'il y a trouvé.
public enum Recu: Codable, Hashable, Sendable {
    case papier(Papier)
    case courrier(Courrier)
    case fichier(FichierLu)

    public var papier: Papier? { if case .papier(let p) = self { p } else { nil } }
    public var fichier: FichierLu? { if case .fichier(let f) = self { f } else { nil } }
}
