import Foundation
import Noyau

/// La société d'exemple : ce que l'appareil photo verrait, ce que la recherche trouverait, ce que le robot saurait répondre.
public struct Scenario: Decodable, Sendable {
    public struct PapierAPrendre: Decodable, Sendable {
        public var paiement: Paiement.ID
        public var lecture: Lecture
        /// Sur combien de feuilles il tient. Vide : une seule.
        public var pages: Int?
    }

    struct Reponse: Decodable, Sendable {
        var mots: [String]
        var texte: String
        var source: String
    }

    public var maintenant: Moment
    public var papiers: [PapierAPrendre]
    /// Ce que le cabinet demande parfois pour le dossier. Le mois de la démonstration n'en a pas : ils servent aux photos des écrans.
    public var demandes: [Fournisseur]
    var comptes: [Paiement.ID: String]
    var recherches: [Paiement.ID: Recherche]
    public var ticketCarte: Lecture
    public var factureRetrouvee: Lecture
    var reponses: [Reponse]

    public init(dossier: URL) throws {
        self = try Contrat.lire(Self.self, Data(contentsOf: dossier.appending(path: "scenario/scenario.json")))
    }

    public func lecture(pour paiement: Paiement.ID) -> Lecture? { papiers.first { $0.paiement == paiement }?.lecture }
}
