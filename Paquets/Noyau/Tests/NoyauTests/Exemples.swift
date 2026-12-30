import Foundation
@testable import Noyau

/// Les réponses types, lues là où elles sont rangées dans le dépôt.
enum Exemples {
    static let dossier = URL(filePath: #filePath).deletingLastPathComponent()
        .appending(path: "../../../../Exemples").standardizedFileURL

    static func lire<T: Decodable>(_ nom: String, _ type: T.Type = T.self) throws -> T {
        try Contrat.lire(type, Data(contentsOf: dossier.appending(path: nom)))
    }

    static func manque() throws -> Manque { try lire("contrat-v1/manque.json") }
    static func mois() throws -> MoisEnCours { try manque().mois! }
    static func bilan() throws -> BilanEnCours { try manque().bilan! }
}
