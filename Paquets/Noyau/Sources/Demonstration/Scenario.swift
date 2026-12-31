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
        // Celles du reste de l'année disent ce que dit la banque : même jour, même somme.
        let manque = try Contrat.lire(Manque.self, Data(contentsOf: dossier.appending(path: "contrat-v1/manque.json")))
        for f in manque.bilan?.fournisseurs ?? [] {
            let siennes = f.paiements.map { PapierAPrendre(paiement: $0.id, lecture: facture(f.nom, $0)) }
            papiers += siennes
        }
    }

    /// La facture de ce paiement. Sa TVA est au taux des autres factures du même fournisseur, sinon à 20 %.
    private func facture(_ nom: String, _ p: Paiement) -> Lecture {
        let ttc = p.montant?.centimes ?? 0, autre = papiers.first { $0.lecture.fournisseur == nom }?.lecture
        let tva = autre.flatMap { a in a.tva.flatMap { t in a.montant.map { ttc * t.centimes / max(1, $0.centimes) } } } ?? ttc / 6
        return Lecture(
            nature: .facture, fournisseur: nom, jour: p.jour, montant: p.montant, tva: Montant(centimes: tva),
            numero: p.jour.map { "\($0.annee % 100)\($0.mois < 10 ? "0" : "")\($0.mois)-\($0.jour)" }
        )
    }

    public func lecture(pour paiement: Paiement.ID) -> Lecture? { papiers.first { $0.paiement == paiement }?.lecture }
}
