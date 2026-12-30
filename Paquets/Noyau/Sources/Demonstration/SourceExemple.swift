import Foundation
import Noyau

/// Le cabinet, joué par des fichiers. Il répond comme le serveur répondra, en laissant le temps de voir.
public actor SourceExemple: Source {
    private let dossier: URL
    private let scenario: Scenario
    /// Ce qui se passe en quelques minutes chez le cabinet, ici en quelques secondes. Zéro pour les essais.
    private let lenteur: Double
    /// Jusqu'où avance un papier : pour photographier un trajet en cours de route.
    private let arret: Etape
    private var etat: Manque
    private var depots: [Papier.ID: Papier] = [:]
    private var recents: [Papier.ID] = []
    private var questions = 0
    private var essais = 5
    private var sortie: AsyncStream<Manque>.Continuation?
    private var reponses: Task<Void, Never>?

    public init(dossier: URL, lenteur: Double = 1, arret: Etape = .rapprochee) throws {
        self.dossier = dossier
        self.lenteur = lenteur
        self.arret = arret
        scenario = try Scenario(dossier: dossier)
        etat = try Self.lire("manque", dossier)
    }

    private static func lire<T: Decodable & Sendable>(_ nom: String, _ dossier: URL) throws -> T {
        try Contrat.lire(T.self, Data(contentsOf: dossier.appending(path: "contrat-v1/\(nom).json")))
    }

    private func attendre(_ secondes: Double) async {
        guard lenteur > 0 else { return }
        try? await Task.sleep(for: .seconds(secondes * lenteur))
    }

    public func accueil() throws -> Accueil { try Self.lire("accueil", dossier) }
    public func manque() -> Manque { etat }
    public func choisir(_ societe: Societe.ID) {}
    public func papiers() throws -> [Papier] { try recents.reversed().compactMap { depots[$0] } + Self.lire("papiers", dossier) }
    public func documents() throws -> Documents { try Self.lire("documents", dossier) }
    public func conversation() throws -> Conversation { try Self.lire("conversation", dossier) }

    public func nouvelles() -> AsyncStream<Manque> {
        let (flux, sortie) = AsyncStream.makeStream(of: Manque.self)
        self.sortie = sortie
        return flux
    }

    // MARK: Les papiers

    public func deposer(_ depot: Depot) async -> Papier {
        await attendre(1.1)
        let l = depot.lecture, releve = l.nature == .releve, jour = l.jour ?? scenario.maintenant.jour
        let moyen = etat.mois?.fournisseurs.flatMap(\.paiements).first { $0.id == depot.paiement }?.moyen
        let papier = Papier(
            id: "envoi-\(depots.count + 1)", fournisseur: l.fournisseur ?? "Papier", nature: l.nature, jour: jour, montant: l.montant, tva: l.tva,
            origine: depot.origine, sens: .achat,
            suivi: [Suivi(quand: scenario.maintenant), Suivi(lieu: (releve ? "Banque " : "Achats ") + String(jour.annee))],
            comptee: depot.paiement.flatMap { scenario.comptes[$0] },
            reglement: moyen.map { $0 + ", le " + jour.long }, reglementNom: moyen == nil ? nil : l.nature.estFeminin ? "Payée" : "Payé"
        )
        depots[papier.id] = papier
        recents.append(papier.id)
        if let paiement = depot.paiement { etat.mois?.noter(.recu(papier: papier.id), pour: paiement) }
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
        guard let p = depots[id], p.etape < arret else { return nil }
        var quand = scenario.maintenant
        quand.minute += minutes
        depots[id]?.suivi.append(Suivi(quand: quand))
        return depots[id]
    }

    public func chercher(_ paiement: Paiement.ID) async -> Recherche {
        await attendre(1.5)
        let r = scenario.recherches[paiement] ?? Recherche()
        if r.trouve != nil { etat.mois?.noter(.recu(papier: "retrouve-" + paiement), pour: paiement) }
        return r
    }

    public func expliquer(_ paiement: Paiement.ID, _ motif: Motif) { etat.mois?.noter(.explique(motif), pour: paiement) }
    public func revenir(_ paiement: Paiement.ID) { etat.mois?.noter(nil, pour: paiement) }
    public func repondre(_ question: Question.ID, _ choix: String?) { etat.mois?.question?.reponse = choix }
    public func confier(_ proposition: Proposition.ID, _ oui: Bool) {
        guard let i = etat.mois?.propositions.firstIndex(where: { $0.id == proposition }) else { return }
        etat.mois?.propositions[i].acceptee = oui
    }

    // MARK: L'année

    public func noter(_ geste: Geste.ID, _ nouveau: Geste.Etat) {
        etat.bilan?.noter(nouveau, pour: geste, a: scenario.maintenant)
        repondreUnParUn()
    }

    /// Quand tout est demandé, les réponses arrivent l'une après l'autre.
    private func repondreUnParUn() {
        guard lenteur > 0, reponses == nil, let b = etat.bilan, b.aFaire.isEmpty, !b.demandes.isEmpty else { return }
        reponses = Task {
            await attendre(2.4)
            while let g = etat.bilan?.demandes.first {
                etat.bilan?.noter(.recu, pour: g.id)
                sortie?.yield(etat)
                await attendre(2.8)
            }
            reponses = nil
        }
    }

    public func chiffres(stock: Montant?, caisse: Montant?) {
        guard let g = etat.bilan?.gestes.first(where: { $0.genre == .chiffres }) else { return }
        noter(g.id, stock == nil && caisse == nil ? .force : .recu)
    }

    public func lireFichier(_ geste: Geste.ID, _ fichier: Data) throws -> FichierLu { try Self.lire("fichier", dossier) }
    public func sePasserDesPetitsTickets() { etat.bilan?.petits = nil }

    // MARK: Les questions

    public func demander(_ texte: String) async -> Message {
        await attendre(1.2)
        questions += 1
        let mots = texte.simplifie.replacing("\u{a0}", with: "").replacing("\u{202f}", with: "").replacing(" ", with: "")
        guard let r = scenario.reponses.first(where: { $0.mots.contains { mots.contains($0) } }) else {
            return Message(id: "reponse-\(questions)", auteur: .robot, texte: "")
        }
        return Message(id: "reponse-\(questions)", auteur: .robot, texte: r.texte, source: r.source)
    }

    public func lireCourrier(_ photo: Data) async throws -> Courrier {
        await attendre(1.1)
        return try Self.lire("courrier", dossier)
    }

    public func regler(_ rappel: Rappel) {}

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
