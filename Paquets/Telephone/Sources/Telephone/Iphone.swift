import LocalAuthentication
import Noyau
import UIKit

/// Ce que l'application demande à l'iPhone, en dehors de la photo.
public enum Iphone {
    /// Tous les iPhone n'ont pas Face ID.
    public static var moyen: Textes.Acces.Moyen {
        let contexte = LAContext()
        guard contexte.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return .code }
        return contexte.biometryType == .touchID ? .doigt : .visage
    }

    /// Le visage, le doigt, ou à défaut le code de l'iPhone. Faux si la personne renonce.
    public static func reconnaitre() async -> Bool {
        let contexte = LAContext()
        guard contexte.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return true }
        return (try? await contexte.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: Textes.Acces.raison)) ?? false
    }

    public static func copier(_ texte: String) { UIPasteboard.general.string = texte }
}
