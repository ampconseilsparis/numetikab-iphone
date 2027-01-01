import Foundation
import Noyau

/// Le cabinet, joué par des fichiers. Il répond comme le serveur répondra, en laissant le temps de voir.
public actor SourceExemple: Source {
    /// Ce qui a changé depuis le premier jour.
    private struct Memoire: Codable {
        var etat: Manque
        var rappel: Rappel?
        var recus: [Envoi.ID: Recu] = [:]
        var papiers: [Papier] = []
        /// Venus d'une autre application, pas encore triés.
        var aTrier: [Papier.ID: Depot] = [:]
        var echanges: [Message] = []
        var nonLus: Int?
        /// Vide tant que rien n'a changé, ou dans un souvenir écrit avant que cette partie existe.
        var gestion: Gestion?
    }

    private let dossier: URL
    private let scenario: Scenario
    /// Ce qui se passe en quelques minutes chez le cabinet, ici en quelques secondes. Zéro pour les essais.
    private let lenteur: Double
    /// Jusqu'où avance un papier : pour photographier un trajet en cours de route.
    private let arret: Etape
    /// Où il l'écrit, pour s'en souvenir quand l'application se rouvre. Vide : il repart chaque fois du premier jour.
    private let memoire: URL?
    private var m: Memoire { didSet { garder() } }
    /// L'application vient de se rouvrir, et ce qu'elle avait envoyé n'est peut-être pas fini.
    private var revient = false
    private var essais = 5
    private var sortie: AsyncStream<Nouvelle>.Continuation?
    private var retours: Task<Void, Never>?

    public init(dossier: URL, lenteur: Double = 1, arret: Etape = .rapprochee, memoire: URL? = nil) throws {
        self.dossier = dossier
        self.lenteur = lenteur
        self.arret = arret
        self.memoire = memoire
        scenario = try Scenario(dossier: dossier)
        if let ecrit = memoire.flatMap({ try? Data(contentsOf: $0) }), let avant = try? JSONDecoder().decode(Memoire.self, from: ecrit) {
            m = avant
            revient = true
        } else {
            m = try Memoire(etat: Self.lire("manque", dossier))
        }
    }

    private func garder() {
        guard let memoire else { return }
        try? FileManager.default.createDirectory(at: memoire.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(m).write(to: memoire, options: .atomic)
    }

    /// Le cabinet a continué pendant que l'application était fermée.
    private func reprendre() {
        guard revient else { return }
        revient = false
        for id in m.aTrier.keys { _ = trier(id) }
        for g in m.etat.bilan?.gestes ?? [] where g.etat == .lecture { m.etat.bilan?.noter(.recu, pour: g.id) }
        for p in m.papiers where p.nature != .document {
            for minutes in [3, 4] { _ = avancer(p.id, minutes) }
        }
        for q in m.echanges where q.auteur == .client { repondre(a: q) }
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
        a.rappel = m.rappel ?? a.rappel
        return a
    }

    public func manque() -> Manque {
        reprendre()
        return m.etat
    }

    public func choisir(_ societe: Societe.ID) {}
    public func papiers() throws -> [Papier] {
        reprendre()
        return try m.papiers.reversed() + Self.lire("papiers", dossier)
    }

    public func documents() throws -> Documents { try Self.lire("documents", dossier) }

    public func conversation() throws -> Conversation {
        reprendre()
        var c: Conversation = try Self.lire("conversation", dossier)
        c.nonLus = m.nonLus
        c.messages += m.echanges
        c.idees.removeAll { idee in m.echanges.contains { $0.texte == idee } }
        return c
    }

    public func contenu(_ document: ASigner.ID) throws -> Data { try Data(contentsOf: dossier.appending(path: "scenario/\(document).pdf")) }

    /// Ses papiers sont dessinés : ils n'ont pas d'original.
    public func original(_ piece: PieceRangee) throws -> Data { throw PasPris() }

    public func lues(_ document: ASigner.ID, _ pages: Set<Int>) -> Bool { true }
    public func pageOuSigner(_ document: ASigner.ID) -> URL? { nil }

    public func gestion() throws -> Gestion { try m.gestion ?? Self.lire("gestion", dossier) }

    public func nouvelles() -> AsyncStream<Nouvelle> {
        let (flux, sortie) = AsyncStream.makeStream(of: Nouvelle.self)
        self.sortie = sortie
        return flux
    }

    // MARK: Les papiers

    public func deposer(_ envoi: Envoi.ID, _ depot: Depot) async throws -> Recu {
        await attendre(1.1)
        if let deja = m.recus[envoi] { return deja }
        let recu: Recu
        switch depot.genre {
        case .papier: recu = .papier(noter(lu(depot, numero)))
        case .aTrier:
            let jour = scenario.maintenant.jour, nom = Textes.Partage.nom(depot.nom)
            m.aTrier[numero] = depot
            recu = .papier(noter(Papier(id: numero, fournisseur: nom, nature: .document, jour: jour, origine: depot.origine, suivi: [Suivi(quand: scenario.maintenant)])))
        case .annee: recu = .fichier(try ouvrir(depot))
        case .courrier:
            let courrier: Courrier = try Self.lire("courrier", dossier)
            m.echanges.append(Message(id: envoi, auteur: .client, texte: "", courrier: courrier))
            recu = .courrier(courrier)
        }
        m.recus[envoi] = recu
        m.etat.recevoir(recu, depot)
        if case .fichier(let f) = recu, f.lues == 0, let g = depot.geste { ranger(g) }
        return recu
    }

    /// Un relevé en photo répond pour l'année. Une année de factures se lit en entier. Un autre fichier attend que l'agent l'ouvre.
    private func ouvrir(_ depot: Depot) throws -> FichierLu {
        if depot.origine == .photo { return FichierLu(lues: 1) }
        let g = m.etat.bilan?.gestes.first { $0.id == depot.geste }
        return g?.genre == .mail ? FichierLu(lues: 0) : try Self.lire("fichier", dossier)
    }

    /// L'agent a ouvert le fichier : tout ce qu'il contient est rangé.
    private func ranger(_ geste: Geste.ID) {
        Task {
            await attendre(3.4)
            guard m.etat.bilan?.gestes.first(where: { $0.id == geste })?.etat == .lecture else { return }
            m.etat.bilan?.noter(.recu, pour: geste)
            sortie?.yield(.manque(m.etat))
        }
    }

    private var numero: Papier.ID { "envoi-\(m.papiers.count + 1)" }

    private func noter(_ p: Papier) -> Papier {
        m.papiers.append(p)
        return p
    }

    /// Le papier tel que le cabinet le range.
    private func lu(_ depot: Depot, _ id: Papier.ID) -> Papier {
        let l = depot.lecture, jour = l.jour ?? scenario.maintenant.jour
        let ligne = m.etat.dus.first { f in f.paiements.contains { $0.id == depot.paiement } }
        if l.nature == .document {
            return Papier(id: id, fournisseur: l.fournisseur ?? Textes.Factures.nom(.document), nature: .document, jour: scenario.maintenant.jour, origine: depot.origine,
                          suivi: [Suivi(quand: scenario.maintenant)], etat: Textes.Envoi.etape(.recue, .document))
        }
        let moyen = ligne?.paiements.first { $0.id == depot.paiement }?.moyen
        let lieu = l.nature == .releve ? "Banque " : l.nature == .ticketZ ? "Ventes " : "Achats "
        return Papier(
            id: id, fournisseur: (l.nature.duMois ? ligne?.nom : nil) ?? l.fournisseur ?? "Papier", nature: l.nature, debut: l.debut, jour: jour, montant: l.montant, tva: l.tva, numero: l.numero,
            origine: depot.origine, sens: l.nature == .ticketZ ? .vente : .achat,
            suivi: [Suivi(quand: scenario.maintenant), Suivi(lieu: lieu + String(jour.annee))],
            comptee: depot.paiement.flatMap { scenario.comptes[$0] },
            reglement: moyen.map { $0 + ", le " + jour.long }, reglementNom: moyen == nil ? nil : l.nature.estFeminin ? "Payée" : "Payé"
        )
    }

    /// L'agent l'ouvre, voit ce que c'est, et le range à sa place : la ligne qui l'attendait disparaît de la liste.
    /// Ici, le nom du fichier suffit à reconnaître un relevé ou un ticket Z. Le reste est la facture suivante de la liste.
    private func trier(_ id: Papier.ID) -> Papier? {
        guard let i = m.papiers.firstIndex(where: { $0.id == id }), var depot = m.aTrier.removeValue(forKey: id) else { return nil }
        let nom = (depot.nom ?? "").simplifie, manquants = Set(m.etat.mois?.aEnvoyer.flatMap(\.manquants).map(\.id) ?? [])
        let nature: Nature = nom.contains("releve") ? .releve : nom.contains("caisse") ? .ticketZ : .facture
        guard let trouve = scenario.papiers.first(where: { $0.lecture.nature == nature && manquants.contains($0.paiement) }) else {
            m.papiers[i].etat = Textes.Partage.regarde((try? accueil())?.cabinet.collaborateur ?? "")
            return m.papiers[i]
        }
        depot.lecture = trouve.lecture
        depot.paiement = trouve.paiement
        m.papiers[i] = lu(depot, id)
        m.etat.recevoir(.papier(m.papiers[i]), depot)
        sortie?.yield(.manque(m.etat))
        return m.papiers[i]
    }

    public func suivre(_ id: Papier.ID) -> AsyncStream<Papier> {
        let (flux, sortie) = AsyncStream.makeStream(of: Papier.self)
        Task {
            if m.aTrier[id] != nil {
                await attendre(2.6)
                if let p = trier(id) { sortie.yield(p) }
            }
            // Personne ne sait encore ce que c'est : il attend là.
            if m.papiers.first(where: { $0.id == id })?.nature != .document {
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
        guard let i = m.papiers.firstIndex(where: { $0.id == id }), m.papiers[i].etape < arret else { return nil }
        var quand = scenario.maintenant
        quand.minute += minutes
        m.papiers[i].suivi.append(Suivi(quand: quand))
        return m.papiers[i]
    }

    public func chercher(_ paiement: Paiement.ID) async -> Recherche {
        await attendre(1.5)
        let r = scenario.recherches[paiement] ?? Recherche()
        if r.trouve != nil { m.etat.noter(.recu(papier: "retrouve-" + paiement), pour: paiement) }
        return r
    }

    // MARK: Ses réponses

    public func repondre(_ reponse: Reponse) async {
        if case .rappel(let quand) = reponse.quoi { m.rappel = quand }
        if case .message(let id, let texte) = reponse.quoi { _ = await demander(texte, id: id) }
        m.etat.appliquer(reponse)
        if var g = try? gestion() {
            g.appliquer(reponse)
            m.gestion = g
        }
        repondreUnParUn()
    }

    /// Quand tout est demandé pour l'année, les fournisseurs répondent l'un après l'autre.
    private func repondreUnParUn() {
        guard lenteur > 0, retours == nil, let b = m.etat.bilan, b.aFaire.isEmpty, !b.demandes.isEmpty else { return }
        retours = Task {
            await attendre(2.4)
            while let g = m.etat.bilan?.demandes.first {
                m.etat.bilan?.noter(.recu, pour: g.id)
                sortie?.yield(.manque(m.etat))
                await attendre(2.8)
            }
            retours = nil
        }
    }

    public func demander(_ question: String, id: Message.ID) async -> Message {
        await attendre(1.2)
        let q = Message(id: id, auteur: .client, texte: question), attente = Message(id: Self.attente(q), auteur: .robot, texte: "")
        guard !m.echanges.contains(where: { $0.id == id }) else { return attente }
        m.echanges += [q, attente]
        if lenteur == 0 {
            repondre(a: q)
        } else {
            Task {
                await attendre(5)
                repondre(a: q)
            }
        }
        return attente
    }

    private static func attente(_ q: Message) -> Message.ID { q.id + "-attend" }

    /// Le robot a préparé la réponse, le cabinet l'a relue : elle prend la place de la bulle qui attendait. Sans réponse connue, elle attend encore.
    private func repondre(a q: Message) {
        let mots = q.texte.simplifie.replacing("\u{a0}", with: "").replacing("\u{202f}", with: "").replacing(" ", with: "")
        guard let i = m.echanges.firstIndex(where: { $0.id == Self.attente(q) }), let r = scenario.reponses.first(where: { $0.mots.contains { mots.contains($0) } }) else { return }
        m.echanges[i] = Message(id: "reponse-" + q.id, auteur: .cabinet, texte: r.texte, source: r.source)
        m.nonLus = (m.nonLus ?? 0) + 1
        if let c = try? conversation() { sortie?.yield(.conversation(c, societe: m.etat.societe)) }
    }

    public func lue(_ message: Message.ID) { m.nonLus = nil }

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
    public func oublier() async {}

    /// Partout, et effacer ses données : la démonstration repart du premier jour.
    public func fermerAcces(partout: Bool) async {
        await attendre(0.4)
        if partout, let debut: Manque = try? Self.lire("manque", dossier) { m = Memoire(etat: debut) }
    }
}
