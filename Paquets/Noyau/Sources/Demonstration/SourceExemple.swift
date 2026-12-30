import Foundation
import Noyau

/// Le cabinet, joué par des fichiers. Il répond comme le serveur répondra, en laissant le temps de voir.
public actor SourceExemple: Source {
    private let dossier: URL
    private let scenario: Scenario
    /// Ce qui se passe en quelques minutes chez le cabinet, ici en quelques secondes. Zéro pour les essais.
    private let lenteur: Double
    private var depots: [Papier.ID: Papier] = [:]
    private var questions = 0
    private var essais = 5

    public init(dossier: URL, lenteur: Double = 1) throws {
        self.dossier = dossier
        self.lenteur = lenteur
        scenario = try Scenario(dossier: dossier)
    }

    private func lire<T: Decodable & Sendable>(_ nom: String) throws -> T {
        try Contrat.lire(T.self, Data(contentsOf: dossier.appending(path: "contrat-v1/\(nom).json")))
    }

    private func attendre(_ secondes: Double) async {
        guard lenteur > 0 else { return }
        try? await Task.sleep(for: .seconds(secondes * lenteur))
    }

    public func accueil() throws -> Accueil { try lire("accueil") }
    public func manque() throws -> Manque { try lire("manque") }
    public func papiers() throws -> [Papier] { try lire("papiers") }
    public func documents() throws -> Documents { try lire("documents") }
    public func conversation() throws -> Conversation { try lire("conversation") }

    // MARK: Les papiers

    public func deposer(_ depot: Depot) async throws -> Papier {
        await attendre(1.1)
        let l = depot.lecture, releve = l.nature == .releve, jour = l.jour ?? scenario.maintenant.jour
        let moyen = try manque().mois?.fournisseurs.flatMap(\.paiements).first { $0.id == depot.paiement }?.moyen
        let papier = Papier(
            id: "envoi-\(depots.count + 1)", fournisseur: l.fournisseur ?? "Papier", nature: l.nature, jour: jour, montant: l.montant, tva: l.tva,
            origine: depot.origine, sens: .achat,
            suivi: [Suivi(quand: scenario.maintenant), Suivi(lieu: (releve ? "Banque " : "Achats ") + String(jour.annee))],
            comptee: depot.paiement.flatMap { scenario.comptes[$0] },
            reglement: moyen.map { $0 + ", le " + jour.long }, reglementNom: moyen == nil ? nil : l.nature.estFeminin ? "Payée" : "Payé"
        )
        depots[papier.id] = papier
        return papier
    }

    public func suivre(_ id: Papier.ID) -> AsyncStream<Papier> {
        let (flux, sortie) = AsyncStream.makeStream(of: Papier.self)
        Task {
            for (secondes, minutes) in [(2.6, 3), (2.0, 4)] {
                await attendre(secondes)
                if let p = avancer(id, minutes) { sortie.yield(p) }
            }
            sortie.finish()
        }
        return flux
    }

    private func avancer(_ id: Papier.ID, _ minutes: Int) -> Papier? {
        var quand = scenario.maintenant
        quand.minute += minutes
        depots[id]?.suivi.append(Suivi(quand: quand))
        return depots[id]
    }

    public func chercher(_ paiement: Paiement.ID) async -> Recherche {
        await attendre(1.5)
        return scenario.recherches[paiement] ?? Recherche()
    }

    public func expliquer(_ paiement: Paiement.ID, _ motif: Motif) async { await attendre(0.2) }
    public func repondre(_ question: Question.ID, _ choix: String) async { await attendre(0.2) }
    public func confier(_ proposition: Proposition.ID, _ oui: Bool) async { await attendre(0.2) }

    // MARK: L'année

    public func noter(_ geste: Geste.ID, _ etat: Geste.Etat) async { await attendre(0.2) }
    public func chiffres(stock: Montant?, caisse: Montant?) async { await attendre(0.2) }
    public func lireFichier(_ geste: Geste.ID, _ fichier: Data) throws -> FichierLu { try lire("fichier") }
    public func sePasserDesPetitsTickets() async { await attendre(0.2) }

    // MARK: Les questions

    public func demander(_ texte: String) async -> Message {
        await attendre(1.2)
        questions += 1
        let mots = texte.simplifie.replacing("\u{a0}", with: "").replacing(" ", with: "")
        guard let r = scenario.reponses.first(where: { $0.mots.contains { mots.contains($0) } }) else {
            return Message(id: "reponse-\(questions)", auteur: .robot, texte: "")
        }
        return Message(id: "reponse-\(questions)", auteur: .robot, texte: r.texte, source: r.source)
    }

    public func lireCourrier(_ photo: Data) async throws -> Courrier {
        await attendre(1.1)
        return try lire("courrier")
    }

    public func regler(_ rappel: Rappel) async { await attendre(0.2) }

    // MARK: L'accès

    public func envoyerCode(_ mail: String) async {
        await attendre(0.8)
        essais = 5
    }

    /// Le code de la démonstration : 1 2 3 4 5 6.
    public func entrer(_ mail: String, code: String) async throws(Refus) {
        await attendre(0.6)
        guard essais > 0 else { throw .tropDEssais }
        guard code == "123456" else {
            essais -= 1
            throw essais > 0 ? .mauvaisCode(reste: essais) : .tropDEssais
        }
    }

    public func fermerAcces(partout: Bool) async { await attendre(0.4) }
}
