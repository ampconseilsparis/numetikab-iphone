import Liaison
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

    /// Le visage reconnu à la dernière ouverture, et ce qui l'attend pour lire.
    private nonisolated struct Visage {
        var reconnu: Reconnu?
        var attendent: [CheckedContinuation<Reconnu, Never>] = []
    }

    private nonisolated static let visage = Mutex(Visage())

    /// Il ouvre aussi la clé qui lit, sans être redemandé. Pas encore reconnu : on attend qu'il le soit, sans rien lui demander d'ici.
    public nonisolated static func reconnu() async -> Reconnu {
        await withCheckedContinuation { suite in
            let deja = visage.withLock { v in
                if v.reconnu == nil { v.attendent.append(suite) }
                return v.reconnu
            }
            if let deja { suite.resume(returning: deja) }
        }
    }

    /// Le visage, le doigt, ou à défaut le code de l'iPhone. Faux si la personne renonce.
    public static func reconnaitre() async -> Bool {
        let contexte = LAContext()
        visage.withLock { $0.reconnu = nil }
        guard contexte.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return true }
        guard (try? await contexte.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: Textes.Acces.raison)) == true else { return false }
        let reconnu = Reconnu(contexte: contexte)
        let attendent = visage.withLock { v in
            defer { v.attendent = [] }
            v.reconnu = reconnu
            return v.attendent
        }
        for a in attendent { a.resume(returning: reconnu) }
        return true
    }

    /// L'iPhone laisse une trentaine de secondes à ce travail, même quand l'application n'est plus à l'écran.
    public static func finir(_ travail: @escaping @MainActor () async -> Void) {
        // Et si ça ne suffit pas, il réveillera l'application plus tard.
        Relance.demander()
        let sursis = Sursis()
        let tache = Task {
            await travail()
            sursis.rendre()
        }
        sursis.id = UIApplication.shared.beginBackgroundTask {
            tache.cancel()
            sursis.rendre()
        }
    }

    public static func copier(_ texte: String) { UIPasteboard.general.string = texte }
}

/// Le temps que l'iPhone prête. Il se rend une fois, dès que c'est fini.
private final class Sursis {
    var id = UIBackgroundTaskIdentifier.invalid

    func rendre() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
