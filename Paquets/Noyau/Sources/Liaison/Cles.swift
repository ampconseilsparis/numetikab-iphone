import Foundation

/// Ce que le téléphone a le droit de faire avec chacune de ses deux clés.
public enum GenreCle: String, Sendable, CaseIterable {
    /// Envoyer un papier : rien à montrer, même quand il part tout seul, plus tard.
    case envoyer
    /// Lire ce que garde le cabinet : le visage, le doigt ou le code, à chaque fois.
    case lire
}

/// Les deux clés de cet iPhone. Elles naissent dans sa puce et n'en sortent jamais : le cabinet ne garde que leur moitié publique.
public protocol TrousseauCles: Sendable {
    /// Deux clés neuves. Les anciennes s'effacent.
    func fabriquer() throws -> [GenreCle: Data]
    /// La clé qui lit ne sert qu'une fois la personne reconnue : on l'attend ici. Celle qui envoie est toujours prête.
    func attendre(_ genre: GenreCle) async
    func signer(_ message: Data, _ genre: GenreCle) async throws -> Data
    /// Le nom que le cabinet a donné à ce téléphone. Vide : personne n'y est entré. Lève une erreur quand l'iPhone, verrouillé, ne peut rien dire.
    var appareil: String? { get throws }
    func retenir(appareil: String) throws
    func oublier()
}

public enum CleAbsente: Error {
    case absente
    /// Cet iPhone n'a pas de code.
    case sansCode
    /// Ce que répond le trousseau de l'iPhone.
    case refusee(Int32)
}
