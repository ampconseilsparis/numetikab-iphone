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
    private nonisolated static let dernier = Mutex<LAContext?>(nil)
    public nonisolated static func reconnu() -> LAContext? { dernier.withLock { $0 } }

    /// Le visage, le doigt, ou à défaut le code de l'iPhone. Faux si la personne renonce.
    public static func reconnaitre() async -> Bool {
        let contexte = LAContext()
        guard contexte.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return true }
        let oui = (try? await contexte.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: Textes.Acces.raison)) ?? false
        dernier.withLock { $0 = oui ? contexte : nil }
        return oui
    }

    public static func copier(_ texte: String) { UIPasteboard.general.string = texte }
}
