import CryptoKit
import Foundation
import LocalAuthentication
import Security

/// Ce que le téléphone a le droit de faire avec chacune de ses deux clés.
public nonisolated enum GenreCle: String, Sendable, CaseIterable {
    /// Envoyer un papier : le téléphone déverrouillé suffit.
    case envoyer
    /// Lire ce que garde le cabinet : le visage, le doigt ou le code, à chaque fois.
    case lire
}

/// Les deux clés de cet iPhone. Elles naissent dans sa puce et n'en sortent jamais : le cabinet ne garde que leur moitié publique.
public nonisolated protocol TrousseauCles: Sendable {
    /// Deux clés neuves. Les anciennes s'effacent.
    func fabriquer() throws -> [GenreCle: Data]
    func signer(_ message: Data, _ genre: GenreCle) throws -> Data
    /// Le nom que le cabinet a donné à ce téléphone.
    var appareil: String? { get }
    func retenir(appareil: String) throws
    func oublier()
}

public nonisolated enum CleAbsente: Error { case absente, refusee(OSStatus) }

public nonisolated struct ClesDeLaPuce: TrousseauCles {
    /// Le visage déjà reconnu à l'ouverture : l'iPhone ne le redemande pas une seconde fois.
    private let reconnu: @Sendable () -> LAContext?

    public init(reconnu: @escaping @Sendable () -> LAContext?) { self.reconnu = reconnu }

    public func fabriquer() throws -> [GenreCle: Data] {
        oublier()
        var publiques: [GenreCle: Data] = [:]
        for genre in GenreCle.allCases {
            var drapeaux: SecAccessControlCreateFlags = .privateKeyUsage
            if genre == .lire { drapeaux.insert(.userPresence) }
            guard let acces = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, drapeaux, nil) else { throw CleAbsente.absente }
            let cle = try SecureEnclave.P256.Signing.PrivateKey(accessControl: acces)
            try poser(cle.dataRepresentation, genre.rawValue)
            publiques[genre] = cle.publicKey.x963Representation
        }
        return publiques
    }

    public func signer(_ message: Data, _ genre: GenreCle) throws -> Data {
        guard let garde = lire(genre.rawValue) else { throw CleAbsente.absente }
        let cle = try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: garde, authenticationContext: genre == .lire ? reconnu() : nil)
        return try cle.signature(for: message).derRepresentation
    }

    public var appareil: String? { lire("appareil").flatMap { String(data: $0, encoding: .utf8) } }
    public func retenir(appareil: String) throws { try poser(Data(appareil.utf8), "appareil") }
    public func oublier() { SecItemDelete(place(nil) as CFDictionary) }

    // MARK: Le trousseau de l'iPhone

    private func place(_ nom: String?) -> [CFString: Any] {
        var q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "fr.numetikab.client.acces"]
        if let nom { q[kSecAttrAccount] = nom }
        return q
    }

    private func poser(_ donnees: Data, _ nom: String) throws {
        var q = place(nom)
        SecItemDelete(q as CFDictionary)
        q[kSecValueData] = donnees
        q[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let etat = SecItemAdd(q as CFDictionary, nil)
        guard etat == errSecSuccess else { throw CleAbsente.refusee(etat) }
    }

    private func lire(_ nom: String) -> Data? {
        var q = place(nom)
        q[kSecReturnData] = true
        var trouve: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &trouve) == errSecSuccess else { return nil }
        return trouve as? Data
    }
}
