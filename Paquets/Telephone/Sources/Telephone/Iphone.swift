import LocalAuthentication
import Noyau
import Synchronization
import UIKit

/// Ce que l'application demande à l'iPhone, en dehors de la photo.
public enum Iphone {
    /// Tous les iPhone n'ont pas Face ID.
    public static var moyen: Textes.Acces.Moyen {
        let contexte = LAContext()
        guard contexte.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return .code }
        return contexte.biometryType == .touchID ? .doigt : .visage
    }

    /// Le visage reconnu à la dernière ouverture : il ouvre aussi la clé qui lit, sans être redemandé.
    private nonisolated static let dernier = Mutex<Reconnu?>(nil)
    public nonisolated static func reconnu() -> LAContext? { dernier.withLock { $0 }?.contexte }

    /// Le visage, le doigt, ou à défaut le code de l'iPhone. Faux si la personne renonce.
    public static func reconnaitre() async -> Bool {
        let contexte = LAContext()
        guard contexte.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return true }
        let oui = (try? await contexte.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: Textes.Acces.raison)) ?? false
        let reconnu = oui ? Reconnu(contexte: contexte) : nil
        dernier.withLock { $0 = reconnu }
        return oui
    }

    public static func copier(_ texte: String) { UIPasteboard.general.string = texte }
}

/// Le visage reconnu, gardé tel quel : plus personne ne le modifie, il ne fait qu'ouvrir la clé.
private nonisolated struct Reconnu: @unchecked Sendable {
    let contexte: LAContext
}
