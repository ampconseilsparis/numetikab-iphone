import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Liaison
import Synchronization

/// Un cabinet qui tient dans la main : il ouvre et ferme ses sessions comme le vrai, répond les exemples du dépôt, et note tout ce qu'il reçoit.
actor CabinetDePoche {
    struct Demande: Sendable {
        var route: String
        var corps = Data()
        var type = ""
        var session: GenreCle?

        /// Les morceaux d'un formulaire, par leur nom.
        var morceaux: [String: String] {
            guard let bord = type.components(separatedBy: "boundary=").last else { return [:] }
            var tous: [String: String] = [:]
            for m in String(decoding: corps, as: UTF8.self).components(separatedBy: "--" + bord) {
                guard let vide = m.range(of: "\r\n\r\n"), let nom = m[..<vide.lowerBound].components(separatedBy: "name=\"").dropFirst().first?.prefix(while: { $0 != "\"" }) else { continue }
                tous[String(nom)] = String(m[vide.upperBound...].dropLast(1))
            }
            return tous
        }
    }

    private static let exemples = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../Exemples/contrat-v1").standardizedFileURL
    private static let fichiers = ["accueil": "accueil", "manque": "manque", "papiers": "papiers", "conversation": "conversation", "documents": "documents", "messages": "message", "gestion": "argent"]

    private(set) var recues: [Demande] = []
    var routes: [String] { recues.map(\.route) }
    /// Ce qu'il répond à une route, au lieu de l'exemple.
    private var imposees: [String: (Data, Int)] = [:]
    private var sessions: [String: GenreCle] = [:]
    private var defi = 0
    private var ferme = false

    func imposer(_ route: String, _ reponse: String, _ statut: Int = 200) { imposees[route] = (Data(reponse.utf8), statut) }
    func oublierLesSessions() { sessions = [:] }
    func fermer() { ferme = true }
    func noter(_ quoi: String) { recues.append(Demande(route: quoi)) }

    func repondre(_ r: URLRequest) throws -> (Data, Int) {
        let route = String((r.url?.path ?? "").dropFirst("/api/v1/".count)), corps = r.httpBody ?? Data()
        let session = r.value(forHTTPHeaderField: "Authorization").flatMap { sessions[String($0.dropFirst("Bearer ".count))] }
        recues.append(Demande(route: route, corps: corps, type: r.value(forHTTPHeaderField: "Content-Type") ?? "", session: session))
        if let r = imposees[route] { return r }
        switch route {
        case "acces/demander": return (Data(), 204)
        case "acces/confirmer":
            let bon = String(decoding: corps, as: UTF8.self).contains("123456")
            return bon ? (Data(#"{"appareil":"tel-1","prenom":"Nadia"}"#.utf8), 200) : (Data(#"{"refus":"mauvais","reste":4}"#.utf8), 403)
        case "session/defi":
            defi += 1
            return (Data(#"{"defi":"defi-\#(defi)"}"#.utf8), 200)
        case "session/ouvrir": return try ouvrir(corps)
        default: break
        }
        guard session != nil else { return (Data(#"{"refus":"session"}"#.utf8), 401) }
        if r.httpMethod == "POST", route.hasSuffix("/papiers") { return try (Data(contentsOf: Self.exemples.appending(path: "depot.json")), 200) }
        guard let f = Self.fichiers[route.components(separatedBy: "/").last ?? ""] else { return (Data("{}".utf8), 200) }
        return try (Data(contentsOf: Self.exemples.appending(path: f + ".json")), 200)
    }

    /// La signature doit porter sur le dernier défi, et venir de la bonne clé.
    private func ouvrir(_ corps: Data) throws -> (Data, Int) {
        struct Preuve: Decodable { var appareil, defi, genre, signature: String }
        let p = try JSONDecoder().decode(Preuve.self, from: corps)
        let attendue = ClesDEssai.signature("numetikab-session-v1\n\(p.genre)\n\(p.appareil)\ndefi-\(defi)", p.genre)
        guard !ferme, p.appareil == "tel-1", p.defi == "defi-\(defi)", let genre = GenreCle(rawValue: p.genre), p.signature == attendue.base64EncodedString() else {
            return (Data(#"{"refus":"ferme"}"#.utf8), 403)
        }
        let jeton = "session-\(defi)"
        sessions[jeton] = genre
        return (Data(#"{"session":"\#(jeton)","expire":"2027-01-13T14:17"}"#.utf8), 200)
    }
}

/// Les clés d'un iPhone d'essai. Il note quand la personne doit se montrer.
final class ClesDEssai: TrousseauCles {
    private let cabinet: CabinetDePoche
    private let nom = Mutex<String?>(nil)
    private let nu = Mutex(false)

    init(_ cabinet: CabinetDePoche) { self.cabinet = cabinet }

    static func signature(_ message: String, _ genre: String) -> Data { Data("\(genre) signe \(message)".utf8) }

    /// Cet iPhone n'a pas de code.
    func retirerLeCode() { nu.withLock { $0 = true } }

    func fabriquer() throws -> [GenreCle: Data] {
        if nu.withLock({ $0 }) { throw CleAbsente.sansCode }
        oublier()
        return [.envoyer: Data("celle qui envoie".utf8), .lire: Data("celle qui lit".utf8)]
    }

    func attendre(_ genre: GenreCle) async { if genre == .lire { await cabinet.noter("le visage") } }
    func signer(_ message: Data, _ genre: GenreCle) async throws -> Data { Self.signature(String(decoding: message, as: UTF8.self), genre.rawValue) }
    var appareil: String? { nom.withLock { $0 } }
    func retenir(appareil: String) throws { nom.withLock { $0 = appareil } }
    func oublier() { nom.withLock { $0 = nil } }
}
