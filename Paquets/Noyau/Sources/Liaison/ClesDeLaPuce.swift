#if canImport(LocalAuthentication)
import CryptoKit
import Foundation
import LocalAuthentication
import Noyau
import Security

/// Le visage reconnu, gardé tel quel : plus personne ne le modifie, il ne fait qu'ouvrir la clé qui lit.
public struct Reconnu: @unchecked Sendable {
    let contexte: LAContext
    public init(contexte: LAContext) { self.contexte = contexte }
}

/// Les clés restent dans la puce de l'iPhone. Son trousseau n'en garde que l'enveloppe, illisible ailleurs.
public struct ClesDeLaPuce: TrousseauCles {
    /// Ce que l'application partage avec la fenêtre « Partager ». Sans lui, elle garde tout pour elle.
    private let ensemble: String?
    /// Le visage reconnu à l'ouverture : l'iPhone ne le redemande pas une seconde fois. Tant qu'il ne l'est pas, on attend.
    /// Vide dans la fenêtre « Partager » : elle envoie, elle ne lit rien.
    private let reconnu: (@Sendable () async -> Reconnu)?

    public init(ensemble: String?, reconnu: (@Sendable () async -> Reconnu)? = nil) {
        self.ensemble = ensemble
        self.reconnu = reconnu
    }

    public func fabriquer() throws -> [GenreCle: Data] {
        oublier()
        guard LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { throw CleAbsente.sansCode }
        var publiques: [GenreCle: Data] = [:]
        for genre in GenreCle.allCases {
            var drapeaux: SecAccessControlCreateFlags = .privateKeyUsage
            if genre == .lire { drapeaux.insert(.userPresence) }
            guard let acces = SecAccessControlCreateWithFlags(nil, quand(genre.rawValue), drapeaux, nil) else { throw CleAbsente.absente }
            let cle = try SecureEnclave.P256.Signing.PrivateKey(accessControl: acces)
            try poser(cle.dataRepresentation, genre.rawValue)
            publiques[genre] = cle.publicKey.x963Representation
        }
        return publiques
    }

    public func attendre(_ genre: GenreCle) async { if genre == .lire { _ = await reconnu?() } }

    public func signer(_ message: Data, _ genre: GenreCle) async throws -> Data {
        guard let garde = try lire(genre.rawValue) else { throw CleAbsente.absente }
        let visage: Reconnu? = if genre == .lire { await reconnu?() } else { nil }
        // Il a retiré le code de son iPhone : la puce ne signe plus rien pour lui.
        if genre == .lire, !LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) { throw CleAbsente.sansCode }
        let cle = try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: garde, authenticationContext: visage?.contexte)
        return try cle.signature(for: message).derRepresentation
    }

    public var appareil: String? { get throws { try lire(Self.nom).flatMap { String(data: $0, encoding: .utf8) } } }
    public func retenir(appareil: String) throws { try poser(Data(appareil.utf8), Self.nom) }

    /// Chez qui il est entré. La fenêtre « Partager » le lit ici quand l'iPhone ne lui ouvre pas le dossier de l'application.
    public var chez: Reserve.Ici? { (try? lire(Self.ici)).flatMap { try? JSONDecoder().decode(Reserve.Ici.self, from: $0) } }
    public func retenir(chez i: Reserve.Ici) throws { if i != chez { try poser(JSONEncoder().encode(i), Self.ici) } }

    public func oublier() { SecItemDelete(place(nil) as CFDictionary) }

    // MARK: Le trousseau de l'iPhone

    private static let nom = "appareil"
    private static let ici = "chez"

    /// La clé qui lit reste à l'application, téléphone déverrouillé. Le reste sert aussi à « Partager », et quand un papier part tout seul.
    private func quand(_ nom: String) -> CFString {
        nom == GenreCle.lire.rawValue ? kSecAttrAccessibleWhenUnlockedThisDeviceOnly : kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    }

    private func place(_ nom: String?) -> [CFString: Any] {
        var q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "fr.numetikab.client.acces"]
        if let nom { q[kSecAttrAccount] = nom }
        return q
    }

    private func poser(_ donnees: Data, _ nom: String) throws {
        var q = place(nom)
        SecItemDelete(q as CFDictionary)
        q[kSecValueData] = donnees
        q[kSecAttrAccessible] = quand(nom)
        if let ensemble, nom != GenreCle.lire.rawValue {
            q[kSecAttrAccessGroup] = ensemble
            if SecItemAdd(q as CFDictionary, nil) == errSecSuccess { return }
            // Signée autrement, l'application n'a pas ce droit : elle garde tout pour elle, et « Partager » lui laisse l'envoi.
            q[kSecAttrAccessGroup] = nil
        }
        let etat = SecItemAdd(q as CFDictionary, nil)
        guard etat == errSecSuccess else { throw CleAbsente.refusee(etat) }
    }

    /// Il cherche partout où l'application a le droit de regarder. Vide : il n'y a rien. Un iPhone verrouillé, lui, refuse de répondre.
    private func lire(_ nom: String) throws -> Data? {
        var q = place(nom)
        q[kSecReturnData] = true
        var trouve: CFTypeRef?
        let etat = SecItemCopyMatching(q as CFDictionary, &trouve)
        if etat == errSecInteractionNotAllowed { throw CleAbsente.refusee(etat) }
        return etat == errSecSuccess ? trouve as? Data : nil
    }
}
#endif
