import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Noyau

/// Le vrai cabinet, au bout du fil. Tant qu'une partie n'est pas encore branchée chez lui, elle est vide, jamais inventée.
public actor SourceCabinet: Source {
    /// Ce qui n'a pas marché, et qui marchera peut-être plus tard.
    public enum Panne: Error, Equatable {
        case pasLue
        case serveur(Int)
    }

    /// Porte une demande jusqu'au cabinet, et rapporte sa réponse. Les essais y mettent un cabinet de poche.
    public typealias Fil = @Sendable (URLRequest) async throws -> (Data, Int)

    private struct Session { var jeton: String, fin: Date }

    private let adresse: URL
    private let cles: any TrousseauCles
    private let telephone: Telephone
    private let fil: Fil
    private var sessions: [GenreCle: Session] = [:]
    /// Une seule ouverture à la fois : cinq demandes ensemble ne demandent pas cinq fois le visage.
    private var ouverture: [GenreCle: Task<String, any Error>] = [:]
    private var societe: Societe.ID?
    private var connues: [Societe] = []
    /// Ce que le cabinet a répondu la dernière fois, mot pour mot : on n'annonce que ce qui change.
    private var derniers: [String: Data] = [:]

    /// Comment ce téléphone se présente.
    public struct Telephone: Sendable {
        var nom: String, modele: String, version: String
        public init(nom: String, modele: String, version: String) {
            self.nom = nom
            self.modele = modele
            self.version = version
        }
    }

    public init(adresse: URL, cles: any TrousseauCles, telephone: Telephone, fil: @escaping Fil = SourceCabinet.internet()) {
        self.adresse = adresse.appending(path: "api/v1")
        self.cles = cles
        self.telephone = telephone
        self.fil = fil
    }

    /// Rien de ce qui est lu ne reste sur le disque.
    public static func internet() -> Fil {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.httpCookieStorage = nil
        c.timeoutIntervalForRequest = 30
        let reseau = URLSession(configuration: c)
        return { demande in
            let (donnees, reponse) = try await reseau.data(for: demande)
            return (donnees, (reponse as? HTTPURLResponse)?.statusCode ?? 0)
        }
    }

    // MARK: Entrer

    public func envoyerCode(_ mail: String) async throws {
        _ = try await appeler("POST", "acces/demander", ["mail": mail], sans: true)
    }

    public func entrer(_ mail: String, code: String) async throws(Refus) {
        struct Appareil: Encodable { var nom, modele, version, cleEnvoi, cleLecture: String }
        struct Demande: Encodable { var mail, code: String, appareil: Appareil }
        struct Reponse: Decodable { var appareil: String }
        struct Non: Decodable { var refus: String, reste: Int? }
        let donnees: Data, statut: Int
        do {
            let publiques = try cles.fabriquer()
            guard let envoi = publiques[.envoyer], let lecture = publiques[.lire] else { throw CleAbsente.absente }
            let a = Appareil(nom: telephone.nom, modele: telephone.modele, version: telephone.version, cleEnvoi: envoi.base64EncodedString(), cleLecture: lecture.base64EncodedString())
            (donnees, statut) = try await demander("POST", "acces/confirmer", Contrat.ecrire(Demande(mail: mail, code: code, appareil: a)), jeton: nil)
            if statut == 200 {
                try cles.retenir(appareil: Contrat.lire(Reponse.self, donnees).appareil)
                return
            }
        } catch CleAbsente.sansCode {
            throw .sansCode
        } catch {
            throw .horsLigne
        }
        guard statut == 403, let non = try? Contrat.lire(Non.self, donnees) else { throw .horsLigne }
        switch non.refus {
        case "mauvais": throw .mauvaisCode(reste: non.reste ?? 0)
        case "trop": throw .tropDEssais
        default: throw .codePerime
        }
    }

    public func fermerAcces(partout: Bool) async throws {
        guard let moi = try cles.appareil else { return }
        _ = try await appeler("DELETE", partout ? "appareils?partout=1" : "appareils/\(moi)")
        oublier()
    }

    public func oublier() {
        cles.oublier()
        sessions = [:]
        societe = nil
        connues = []
        derniers = [:]
    }

    // MARK: Lire

    public func accueil() async throws -> Accueil {
        let a: Accueil = try await lire("accueil")
        connues = a.societes
        if societe == nil || !a.societes.contains(where: { $0.id == societe }) { societe = a.societes.first?.id }
        return a
    }

    public func choisir(_ s: Societe.ID) { societe = s }

    public func manque() async throws -> Manque {
        guard let s = try await ici() else { return Manque() }
        return try await lire("societes/\(s)/manque")
    }

    public func papiers() async throws -> [Papier] {
        guard let s = try await ici() else { return [] }
        return try await lire("societes/\(s)/papiers")
    }

    public func documents() async throws -> Documents {
        guard let s = try await toutVoir() else { return Documents(rayons: [], documents: []) }
        return try await lire("societes/\(s)/documents")
    }

    public func conversation() async throws -> Conversation {
        guard let s = try await toutVoir() else { return Conversation() }
        return try await lire("societes/\(s)/conversation")
    }

    public func gestion() async throws -> Gestion {
        struct ASignerTous: Decodable { var signatures: [ASigner] }
        guard let s = try await toutVoir() else { return Gestion(societe: societe ?? "") }
        do {
            return try await lire("societes/\(s)/gestion")
        } catch is PasPris {
            // Ce cabinet n'a pas encore cette partie : il ne sait que faire signer.
            var g = Gestion(societe: s)
            g.signatures = try await (lire("societes/\(s)/signatures") as ASignerTous).signatures
            return g
        }
    }

    public func original(_ piece: PieceRangee) async throws -> Data {
        switch piece {
        case .document(let id): try await appeler("GET", "documents/\(id)/contenu")
        case .papier(let id): try await appeler("GET", "papiers/\(id)/contenu")
        }
    }

    // MARK: Ce qui change

    /// Toutes les vingt secondes, tant que l'application est à l'écran. Endormie, elle ne demande rien.
    public func nouvelles() -> AsyncStream<Nouvelle> {
        let (flux, sortie) = AsyncStream.makeStream(of: Nouvelle.self)
        let guet = Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(20))
                guard !Task.isCancelled, let self else { break }
                for n in await guetter() { sortie.yield(n) }
            }
            sortie.finish()
        }
        sortie.onTermination = { _ in guet.cancel() }
        return flux
    }

    func guetter() async -> [Nouvelle] {
        // Personne n'a encore été reconnu : rien à demander.
        guard let s = societe else { return [] }
        var neuf: [Nouvelle] = []
        do {
            if let m: Manque = try await change("societes/\(s)/manque") { neuf.append(.manque(m)) }
            if let p: [Papier] = try await change("societes/\(s)/papiers") { neuf.append(.papiers(p, societe: s)) }
            if tout(s), let c: Conversation = try await change("societes/\(s)/conversation") { neuf.append(.conversation(c, societe: s)) }
        } catch {
            // Le cabinet ne répond pas : on y reviendra.
            if error is AccesFerme { neuf.append(.fermee) }
        }
        return neuf
    }

    /// `nouvelles` s'en charge pour tous ses papiers à la fois.
    public func suivre(_ papier: Papier.ID) -> AsyncStream<Papier> { AsyncStream { $0.finish() } }

    // MARK: Envoyer

    public func deposer(_ envoi: Envoi.ID, _ depot: Depot) async throws -> Recu {
        // Un papier pris hier part sans que son visage soit redemandé.
        var ou = depot.societe
        if ou == nil { ou = try await ici() }
        guard let s = ou else { throw AccesFerme() }
        let (type, corps) = try Self.formulaire(Contrat.ecrire(depot), envoi, depot.fichier)
        let d: Data
        do {
            d = try await appeler("POST", "societes/\(s)/papiers", corps: corps, type: type, avec: .envoyer)
        } catch is PasPris {
            throw Envoi.Refus.pasPris
        }
        return switch depot.genre {
        case .papier, .aTrier: try .papier(Contrat.lire(Papier.self, d))
        case .courrier: try .courrier(Contrat.lire(Courrier.self, d))
        case .annee: try .fichier(Contrat.lire(FichierLu.self, d))
        }
    }

    /// La fiche d'abord, l'original ensuite : le cabinet sait ce qu'il reçoit avant de le recevoir.
    /// L'original n'est copié qu'une fois : la fenêtre « Partager » a très peu de mémoire.
    private static func formulaire(_ fiche: Data, _ envoi: Envoi.ID, _ fichier: Data) -> (type: String, corps: Data) {
        let bord = "numetikab-" + UUID().uuidString
        var corps = Data(capacity: fichier.count + fiche.count + 1_000)
        func partie(_ nom: String, _ suite: String, _ valeur: Data) {
            corps.append(contentsOf: "--\(bord)\r\nContent-Disposition: form-data; name=\"\(nom)\"\(suite)\r\n\r\n".utf8)
            corps.append(valeur)
            corps.append(contentsOf: "\r\n".utf8)
        }
        partie("fiche", "\r\nContent-Type: application/json", fiche)
        partie("envoi", "", Data(envoi.utf8))
        partie("fichier", "; filename=\"papier\"\r\nContent-Type: application/octet-stream", fichier)
        corps.append(contentsOf: "--\(bord)--\r\n".utf8)
        return ("multipart/form-data; boundary=" + bord, corps)
    }

    public func repondre(_ r: Reponse) async throws {
        var ou = r.societe
        if ou == nil { ou = try await ici() }
        guard let s = ou else { throw AccesFerme() }
        // Un papier demandé est une question comme une autre : elle va dans la conversation.
        guard case .message(let id, let texte) = r.quoi else {
            _ = try await appeler("POST", "societes/\(s)/reponses", r)
            return
        }
        do {
            _ = try await appeler("POST", "societes/\(s)/messages", ["id": id, "texte": texte])
        } catch Panne.serveur(429) {
            // Trop de questions pour aujourd'hui : elle ne doit pas retenir toutes les réponses d'après.
            throw PasPris()
        }
    }

    public func chercher(_ paiement: Paiement.ID) async throws -> Recherche {
        try Contrat.lire(Recherche.self, await appeler("POST", "paiements/\(paiement)/chercher", [String: String]()))
    }

    public func demander(_ question: String, id: Message.ID) async throws -> Message {
        guard let s = try await toutVoir() else { throw AccesFerme() }
        return try Contrat.lire(Message.self, await appeler("POST", "societes/\(s)/messages", ["id": id, "texte": question]))
    }

    public func lue(_ message: Message.ID) async throws {
        guard let s = try await toutVoir() else { return }
        _ = try await appeler("POST", "societes/\(s)/conversation/lue", ["message": message])
    }

    // MARK: Signer

    public func contenu(_ document: ASigner.ID) async throws -> Data { try await appeler("GET", "signatures/\(document)/contenu") }

    /// Les pages vues partent au cabinet : c'est lui qui dit si tout est lu.
    public func lues(_ document: ASigner.ID, _ pages: Set<Int>) async throws -> Bool {
        struct Lue: Decodable { var lue: Bool }
        let d = try await appeler("POST", "signatures/\(document)/lue", ["vues": pages.map { $0 + 1 }.sorted()])
        return try Contrat.lire(Lue.self, d).lue
    }

    /// La page où signer. Le cabinet ne la donne qu'à qui a tout lu.
    public func pageOuSigner(_ document: ASigner.ID) async throws -> URL? {
        struct Page: Decodable { var adresse: URL }
        return try Contrat.lire(Page.self, await appeler("POST", "signatures/\(document)/signer", [String: String]())).adresse
    }

    public func joindre(_ iphone: AdresseIphone) async throws { _ = try await appeler("PUT", "appareils/moi/adresse", iphone) }

    // MARK: Le fil

    private func ici() async throws -> Societe.ID? {
        if societe == nil { _ = try await accueil() }
        return societe
    }

    /// La société à l'écran, si cette personne a le droit d'en voir plus que ses propres envois.
    private func toutVoir() async throws -> Societe.ID? {
        guard let s = try await ici(), tout(s) else { return nil }
        return s
    }

    private func tout(_ s: Societe.ID) -> Bool { connues.first { $0.id == s }?.droits == .tout }

    private func lire<T: Decodable>(_ route: String) async throws -> T {
        let d = try await appeler("GET", route)
        derniers[route] = d
        return try Contrat.lire(T.self, d)
    }

    /// Vide si rien n'a bougé.
    private func change<T: Decodable>(_ route: String) async throws -> T? {
        let d = try await appeler("GET", route)
        guard d != derniers[route] else { return nil }
        derniers[route] = d
        return try Contrat.lire(T.self, d)
    }

    private func appeler(_ methode: String, _ route: String) async throws -> Data { try await appeler(methode, route, corps: nil, avec: .lire) }

    private func appeler(_ methode: String, _ route: String, _ corps: some Encodable, sans: Bool = false) async throws -> Data {
        try await appeler(methode, route, corps: Contrat.ecrire(corps), avec: sans ? nil : .lire)
    }

    /// Une session finie se rouvre une fois.
    private func appeler(_ methode: String, _ route: String, corps: Data?, type: String = "application/json", avec genre: GenreCle?) async throws -> Data {
        for essai in 0..<2 {
            let jeton: String? = if let genre { try await session(genre) } else { nil }
            let (donnees, statut) = try await demander(methode, route, corps, type: type, jeton: jeton)
            switch statut {
            case 200..<300: return donnees
            case 401 where jeton != nil && essai == 0:
                // Une autre demande a pu la rouvrir pendant ce temps : on ne jette que celle qui vient d'être refusée.
                if let genre, sessions[genre]?.jeton == jeton { sessions[genre] = nil }
            case 413: throw Envoi.Refus.tropLourd
            case 404, 409, 422: throw Self.refus(donnees)
            default: throw Panne.serveur(statut)
            }
        }
        throw Panne.serveur(401)
    }

    /// Ce que le cabinet refuse pour de bon, avec son mot à lui.
    private static func refus(_ donnees: Data) -> any Error {
        struct Non: Decodable { var refus: String }
        let mot = (try? Contrat.lire(Non.self, donnees))?.refus ?? ""
        if mot == "pas_lue" { return Panne.pasLue }
        if let r = Envoi.Refus(rawValue: mot) { return r }
        return PasPris()
    }

    private func demander(_ methode: String, _ route: String, _ corps: Data?, type: String = "application/json", jeton: String?) async throws -> (Data, Int) {
        guard let url = URL(string: adresse.absoluteString + "/" + route) else { throw Panne.serveur(0) }
        var r = URLRequest(url: url)
        r.httpMethod = methode
        r.httpBody = corps
        if corps != nil { r.setValue(type, forHTTPHeaderField: "Content-Type") }
        if let jeton { r.setValue("Bearer " + jeton, forHTTPHeaderField: "Authorization") }
        r.setValue(telephone.version, forHTTPHeaderField: "X-NumetiKab-Version")
        return try await fil(r)
    }

    private func session(_ genre: GenreCle) async throws -> String {
        if let s = sessions[genre], s.fin > .now { return s.jeton }
        if let t = ouverture[genre] { return try await t.value }
        let t = Task { try await ouvrir(genre) }
        ouverture[genre] = t
        defer { ouverture[genre] = nil }
        return try await t.value
    }

    private func ouvrir(_ genre: GenreCle) async throws -> String {
        // Le défi du cabinet ne vaut qu'un instant : on ne le demande qu'une fois la personne reconnue.
        await cles.attendre(genre)
        for _ in 0..<2 {
            if let jeton = try await presenter(genre) {
                // Une minute de marge sur les quinze.
                sessions[genre] = Session(jeton: jeton, fin: .now.addingTimeInterval(14 * 60))
                return jeton
            }
        }
        // Refusé deux fois de suite, avec un défi tout neuf : le cabinet ne connaît plus cet iPhone. L'application efface tout quand elle peut le dire.
        throw AccesFerme()
    }

    /// Vide si le cabinet refuse.
    private func presenter(_ genre: GenreCle) async throws -> String? {
        struct Defi: Decodable { var defi: String }
        struct Preuve: Encodable { var appareil, defi, genre: String, signature: String }
        struct Ouverte: Decodable { var session: String }
        guard let moi = try cles.appareil else { return nil }
        let (d, s1) = try await demander("POST", "session/defi", Contrat.ecrire(["appareil": moi]), jeton: nil)
        guard s1 == 200 else { throw Panne.serveur(s1) }
        let defi = try Contrat.lire(Defi.self, d).defi
        let signature: Data
        do {
            signature = try await cles.signer(Data("numetikab-session-v1\n\(genre.rawValue)\n\(moi)\n\(defi)".utf8), genre)
        } catch CleAbsente.absente {
            return nil
        } catch CleAbsente.sansCode {
            throw Refus.sansCode
        }
        let (o, s2) = try await demander("POST", "session/ouvrir", Contrat.ecrire(Preuve(appareil: moi, defi: defi, genre: genre.rawValue, signature: signature.base64EncodedString())), jeton: nil)
        if s2 == 403 { return nil }
        guard s2 == 200 else { throw Panne.serveur(s2) }
        return try Contrat.lire(Ouverte.self, o).session
    }
}
