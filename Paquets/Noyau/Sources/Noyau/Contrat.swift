import Foundation

/// La façon dont l'application et le serveur s'écrivent : du JSON, des mots français, des centimes entiers.
public enum Contrat {
    public static let version = 1

    public static func lire<T: Decodable>(_ type: T.Type = T.self, _ donnees: Data) throws -> T {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return try d.decode(type, from: donnees)
    }

    public static func ecrire(_ valeur: some Encodable) throws -> Data {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try e.encode(valeur)
    }
}
