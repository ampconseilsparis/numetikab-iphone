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
    private var rappel: Rappel?
    private var recus: [Envoi.ID: Recu] = [:]
    private var papiersRecus: [Papier] = []
    /// Venus d'une autre application, pas encore triés.
    private var aTrier: [Papier.ID: Depot] = [:]
    private var echanges: [Message] = []
    private var essais = 5
    private var sortie: AsyncStream<Manque>.Continuation?
    private var retours: Task<Void, Never>?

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

    // MARK: Ce que le cabinet dit

    public func accueil() throws -> Accueil {
        var a: Accueil = try Self.lire("accueil", dossier)
        a.rappel = rappel ?? a.rappel
        return a
    }

    public func manque() -> Manque { etat }
    public func choisir(_ societe: Societe.ID) {}
    public func papiers() throws -> [Papier] { try papiersRecus.reversed() + Self.lire("papiers", dossier) }
    public func documents() throws -> Documents { try Self.lire("documents", dossier) }

    public func conversation() throws -> Conversation {
        var c: Conversation = try Self.lire("conversation", dossier)
        c.messages += echanges
        c.idees.removeAll { idee in echanges.contains { $0.texte == idee } }
        return c
    }

    public func nouvelles() -> AsyncStream<Manque> {
        let (flux, sortie) = AsyncStream.makeStream(of: Manque.self)
        self.sortie = sortie
        return flux
    }

    // MARK: Les papiers

    public func deposer(_ envoi: Envoi.ID, _ depot: Depot) async throws -> Recu {
        await attendre(1.1)
        if let deja = recus[envoi] { return deja }
        let recu: Recu
        switch depot.genre {
        case .papier: recu = .papier(noter(lu(depot, numero)))
        case .aTrier:
            let jour = scenario.maintenant.jour, nom = Textes.Partage.nom(depot.nom)
            aTrier[numero] = depot
            recu = .papier(noter(Papier(id: numero, fournisseur: nom, nature: .document, jour: jour, origine: depot.origine, suivi: [Suivi(quand: scenario.maintenant)])))
        case .annee: recu = .fichier(try Self.lire("fichier", dossier))
        case .courrier:
            let courrier: Courrier = try Self.lire("courrier", dossier)
            echanges.append(Message(id: envoi, auteur: .client, texte: "", courrier: courrier))
            recu = .courrier(courrier)
        }
        recus[envoi] = recu
        etat.recevoir(recu, depot)
        return recu
    }

    private var numero: Papier.ID { "envoi-\(papiersRecus.count + 1)" }

    private func noter(_ p: Papier) -> Papier {
        papiersRecus.append(p)
        return p
    }

    /// Le papier tel que le cabinet le range.
    private func lu(_ depot: Depot, _ id: Papier.ID) -> Papier {
        let l = depot.lecture, jour = l.jour ?? scenario.maintenant.jour
        let ligne = etat.mois?.fournisseurs.first { f in f.paiements.contains { $0.id == depot.paiement } }
        let moyen = ligne?.paiements.first { $0.id == depot.paiement }?.moyen
        let lieu = l.nature == .releve ? "Banque " : l.nature == .ticketZ ? "Ventes " : "Achats "
        return Papier(
            id: id, fournisseur: (l.nature.duMois ? ligne?.nom : nil) ?? l.fournisseur ?? "Papier", nature: l.nature, debut: l.debut, jour: jour, montant: l.montant, tva: l.tva,
            origine: depot.origine, sens: l.nature == .ticketZ ? .vente : .achat,
            suivi: [Suivi(quand: scenario.maintenant), Suivi(lieu: lieu + String(jour.annee))],
            comptee: depot.paiement.flatMap { scenario.comptes[$0] },
            reglement: moyen.map { $0 + ", le " + jour.long }, reglementNom: moyen == nil ? nil : l.nature.estFeminin ? "Payée" : "Payé"
        )
    }

    /// L'agent l'ouvre, voit ce que c'est, et le range à sa place : la ligne qui l'attendait disparaît de la liste.
    /// Ici, le nom du fichier suffit à reconnaître un relevé ou un ticket Z. Le reste est la facture suivante de la liste.
    private func trier(_ id: Papier.ID) -> Papier? {
        guard let i = papiersRecus.firstIndex(where: { $0.id == id }), var depot = aTrier.removeValue(forKey: id) else { return nil }
        let nom = (depot.nom ?? "").simplifie, manquants = Set(etat.mois?.aEnvoyer.flatMap(\.manquants).map(\.id) ?? [])
        let nature: Nature = nom.contains("releve") ? .releve : nom.contains("caisse") ? .ticketZ : .facture
        guard let trouve = scenario.papiers.first(where: { $0.lecture.nature == nature && manquants.contains($0.paiement) }) else {
            papiersRecus[i].etat = Textes.Partage.regarde((try? accueil())?.cabinet.collaborateur ?? "")
            return papiersRecus[i]
        }
        depot.lecture = trouve.lecture
        depot.paiement = trouve.paiement
        papiersRecus[i] = lu(depot, id)
        etat.recevoir(.papier(papiersRecus[i]), depot)
        sortie?.yield(etat)
        return papiersRecus[i]
    }

    public func suivre(_ id: Papier.ID) -> AsyncStream<Papier> {
        let (flux, sortie) = AsyncStream.makeStream(of: Papier.self)
        Task {
            if aTrier[id] != nil {
                await attendre(2.6)
                if let p = trier(id) { sortie.yield(p) }
            }
            // Personne ne sait encore ce que c'est : il attend là.
            if papiersRecus.first(where: { $0.id == id })?.nature != .document {
                for (secondes, minutes) in [(2.6, 3), (2.0, 4)] {
                    await attendre(secondes)
                    if let p = avancer(id, minutes) { sortie.yield(p) }
                }
            }
            sortie.finish()
        }
        return flux
    }

    private func avancer(_ id: Papier.ID, _ minutes: Int) -> Papier? {
        guard let i = papiersRecus.firstIndex(where: { $0.id == id }), papiersRecus[i].etape < arret else { return nil }
        var quand = scenario.maintenant
        quand.minute += minutes
        papiersRecus[i].suivi.append(Suivi(quand: quand))
        return papiersRecus[i]
    }

    public func chercher(_ paiement: Paiement.ID) async -> Recherche {
        await attendre(1.5)
        let r = scenario.recherches[paiement] ?? Recherche()
        if r.trouve != nil { etat.mois?.noter(.recu(papier: "retrouve-" + paiement), pour: paiement) }
        return r
    }

    // MARK: Ses réponses

    public func repondre(_ reponse: Reponse) {
        if case .rappel(let quand) = reponse.quoi { rappel = quand }
        etat.appliquer(reponse)
        repondreUnParUn()
    }

    /// Quand tout est demandé pour l'année, les fournisseurs répondent l'un après l'autre.
    private func repondreUnParUn() {
        guard lenteur > 0, retours == nil, let b = etat.bilan, b.aFaire.isEmpty, !b.demandes.isEmpty else { return }
        retours = Task {
            await attendre(2.4)
            while let g = etat.bilan?.demandes.first {
                etat.bilan?.noter(.recu, pour: g.id)
                sortie?.yield(etat)
                await attendre(2.8)
            }
            retours = nil
        }
    }

    public func demander(_ question: String) async -> Message {
        await attendre(1.2)
        let mots = question.simplifie.replacing("\u{a0}", with: "").replacing("\u{202f}", with: "").replacing(" ", with: "")
        let sue = scenario.reponses.first { $0.mots.contains { mots.contains($0) } }, n = echanges.count
        let reponse = Message(id: "reponse-\(n)", auteur: .robot, texte: sue?.texte ?? "", source: sue?.source)
        echanges += [Message(id: "question-\(n)", auteur: .client, texte: question), reponse]
        return reponse
    }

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

    public func joindre(_ iphone: AdresseIphone) async {}
    public func fermerAcces(partout: Bool) async { await attendre(0.4) }
}
