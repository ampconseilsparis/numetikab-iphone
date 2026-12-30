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

    /// Envoie un papier. La réponse dit déjà où il est rangé.
    func deposer(_ depot: Depot) async throws -> Papier
    /// La suite de son trajet, jusqu'au paiement retrouvé.
    func suivre(_ papier: Papier.ID) async -> AsyncStream<Papier>
    /// Ce qui change chez le cabinet pendant que l'application est ouverte : une réponse arrivée, une liste refaite.
    func nouvelles() async -> AsyncStream<Manque>
    /// « Je l'ai déjà envoyée » : le cabinet cherche dans tout ce qu'il a reçu.
    func chercher(_ paiement: Paiement.ID) async throws -> Recherche
    func expliquer(_ paiement: Paiement.ID, _ motif: Motif) async throws
    /// « Changer » : le client reprend sa réponse.
    func revenir(_ paiement: Paiement.ID) async throws
    func repondre(_ question: Question.ID, _ choix: String?) async throws
    func confier(_ proposition: Proposition.ID, _ oui: Bool) async throws

    /// Un geste de l'année : le mail est parti, le fichier est là, ou le client continue sans.
    func noter(_ geste: Geste.ID, _ etat: Geste.Etat) async throws
    func chiffres(stock: Montant?, caisse: Montant?) async throws
    func lireFichier(_ geste: Geste.ID, _ fichier: Data) async throws -> FichierLu
    func sePasserDesPetitsTickets() async throws

    func demander(_ texte: String) async throws -> Message
    func lireCourrier(_ photo: Data) async throws -> Courrier
    func regler(_ rappel: Rappel) async throws

    func envoyerCode(_ mail: String) async throws
    func entrer(_ mail: String, code: String) async throws(Refus)
    func fermerAcces(partout: Bool) async throws
}

public enum Refus: Error, Hashable, Sendable {
    case mauvaisCode(reste: Int)
    case codePerime
    case tropDEssais
    case horsLigne
}

/// Un papier prêt à partir : l'original tel qu'il a été pris, et ce que le téléphone en a compris.
public struct Depot: Hashable, Sendable {
    public var fichier: Data
    public var lecture: Lecture
    public var origine: Papier.Origine
    public var paiement: Paiement.ID?

    public init(fichier: Data = Data(), lecture: Lecture, origine: Papier.Origine = .photo, paiement: Paiement.ID? = nil) {
        self.fichier = fichier
        self.lecture = lecture
        self.origine = origine
        self.paiement = paiement
    }
}
