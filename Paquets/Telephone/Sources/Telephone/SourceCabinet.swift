import Foundation
import Noyau

/// Le vrai cabinet, au bout du fil. Tant qu'une partie n'est pas encore branchée chez lui, elle est vide, jamais inventée.
public actor SourceCabinet: Source {
    /// Ce que le serveur a refusé, avec ses mots à lui.
    public enum Panne: Error, Equatable {
        case accesFerme
        case pasLue
        case serveur(Int)
        /// Le cabinet ne sait pas encore faire ça.
        case pasEncore
    }

    private struct Session { var jeton: String, fin: Date }

    private let adresse: URL
    private let cles: any TrousseauCles
    private let telephone: Telephone
    private let reseau: URLSession
    private var sessions: [GenreCle: Session] = [:]
    /// Une seule ouverture à la fois : cinq demandes ensemble ne demandent pas cinq fois le visage.
    private var ouverture: [GenreCle: Task<String, any Error>] = [:]
    private var societe: Societe.ID?

    /// Comment ce téléphone se présente.
    public struct Telephone: Sendable {
        var nom: String, modele: String, version: String
        public init(nom: String, modele: String, version: String) {
            self.nom = nom
            self.modele = modele
            self.version = version
        }
    }

    public init(adresse: URL, cles: any TrousseauCles, telephone: Telephone, reseau: URLSession = .init(configuration: SourceCabinet.discret)) {
        self.adresse = adresse.appending(path: "api/v1")
        self.cles = cles
        self.telephone = telephone
        self.reseau = reseau
    }

    /// Rien de ce qui est lu ne reste sur le disque.
    public static var discret: URLSessionConfiguration {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.httpCookieStorage = nil
        c.timeoutIntervalForRequest = 30
        c.waitsForConnectivity = false
        return c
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
        } catch { throw .horsLigne }
        guard statut == 403, let non = try? Contrat.lire(Non.self, donnees) else { throw .horsLigne }
        switch non.refus {
        case "mauvais": throw .mauvaisCode(reste: non.reste ?? 0)
        case "trop": throw .tropDEssais
        default: throw .codePerime
        }
    }

    public func fermerAcces(partout: Bool) async throws {
        guard let moi = cles.appareil else { return }
        _ = try await appeler("DELETE", partout ? "appareils?partout=1" : "appareils/\(moi)")
        cles.oublier()
        sessions = [:]
    }

    // MARK: Lire

    public func accueil() async throws -> Accueil {
        let a: Accueil = try await lire("accueil")
        connues = a.societes
        if societe == nil || !a.societes.contains(where: { $0.id == societe }) { societe = a.societes.first?.id }
        return a
    }

    public func choisir(_ s: Societe.ID) { societe = s }

    public func documents() async throws -> Documents {
        guard try await voitTout(), let societe else { return Documents(rayons: [], documents: []) }
        return try await lire("societes/\(societe)/documents")
    }

    public func gestion() async throws -> Gestion {
        struct ASignerTous: Decodable { var signatures: [ASigner] }
        guard try await voitTout(), let societe else { return Gestion(societe: societe ?? "") }
        var g = Gestion(societe: societe)
        g.signatures = try await (lire("societes/\(societe)/signatures") as ASignerTous).signatures
        return g
    }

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

    // MARK: Pas encore branché chez le cabinet

    public func manque() async throws -> Manque { Manque(societe: try await ici()) }
    public func papiers() -> [Papier] { [] }
    public func conversation() -> Conversation { Conversation(messages: [], idees: []) }
    public func deposer(_ envoi: Envoi.ID, _ depot: Depot) throws -> Recu { throw Panne.pasEncore }
    public func suivre(_ papier: Papier.ID) -> AsyncStream<Papier> { AsyncStream { $0.finish() } }
    public func nouvelles() -> AsyncStream<Manque> { AsyncStream { $0.finish() } }
    public func chercher(_ paiement: Paiement.ID) throws -> Recherche { throw Panne.pasEncore }
    public func repondre(_ reponse: Reponse) throws { throw Panne.pasEncore }
    public func demander(_ question: String) throws -> Message { throw Panne.pasEncore }

    // MARK: Le fil

    private var connues: [Societe]?

    private func ici() async throws -> Societe.ID? {
        if societe == nil { _ = try await accueil() }
        return societe
    }

    private func voitTout() async throws -> Bool {
        let s = try await ici()
        return connues?.first { $0.id == s }?.droits == .tout
    }

    private func lire<T: Decodable>(_ route: String) async throws -> T { try Contrat.lire(T.self, await appeler("GET", route)) }

    private func appeler(_ methode: String, _ route: String) async throws -> Data { try await appeler(methode, route, String?.none) }

    /// Une session finie se rouvre une fois. Un accès fermé par le cabinet, non.
    private func appeler(_ methode: String, _ route: String, _ corps: (some Encodable)?, sans: Bool = false) async throws -> Data {
        let envoi = try corps.map { try Contrat.ecrire($0) }
        for essai in 0..<2 {
            let jeton = sans ? nil : try await session(.lire)
            let (donnees, statut) = try await demander(methode, route, envoi, jeton: jeton)
            switch statut {
            case 200..<300: return donnees
            case 401 where !sans && essai == 0: sessions[.lire] = nil
            case 401, 403: throw Panne.accesFerme
            case 409: throw Panne.pasLue
            default: throw Panne.serveur(statut)
            }
        }
        throw Panne.accesFerme
    }

    private func demander(_ methode: String, _ route: String, _ corps: Data?, jeton: String?) async throws -> (Data, Int) {
        guard let url = URL(string: adresse.absoluteString + "/" + route) else { throw Panne.serveur(0) }
        var r = URLRequest(url: url)
        r.httpMethod = methode
        r.httpBody = corps
        if corps != nil { r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let jeton { r.setValue("Bearer " + jeton, forHTTPHeaderField: "Authorization") }
        r.setValue(telephone.version, forHTTPHeaderField: "X-NumetiKab-Version")
        let (donnees, reponse) = try await reseau.data(for: r)
        return (donnees, (reponse as? HTTPURLResponse)?.statusCode ?? 0)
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
        struct Defi: Decodable { var defi: String }
        struct Preuve: Encodable { var appareil, defi, genre: String, signature: String }
        struct Ouverte: Decodable { var session: String }
        guard let moi = cles.appareil else { throw Panne.accesFerme }
        let (d, s1) = try await demander("POST", "session/defi", Contrat.ecrire(["appareil": moi]), jeton: nil)
        guard s1 == 200 else { throw Panne.serveur(s1) }
        let defi = try Contrat.lire(Defi.self, d).defi
        let signature = try cles.signer(Data("numetikab-session-v1\n\(genre.rawValue)\n\(moi)\n\(defi)".utf8), genre)
        let (o, s2) = try await demander("POST", "session/ouvrir", Contrat.ecrire(Preuve(appareil: moi, defi: defi, genre: genre.rawValue, signature: signature.base64EncodedString())), jeton: nil)
        guard s2 == 200 else { throw s2 == 401 || s2 == 403 ? Panne.accesFerme : Panne.serveur(s2) }
        let jeton = try Contrat.lire(Ouverte.self, o).session
        // Une minute de marge sur les quinze.
        sessions[genre] = Session(jeton: jeton, fin: .now.addingTimeInterval(14 * 60))
        return jeton
    }
}
