#if os(iOS)
import BackgroundTasks

/// Ce qui n'est pas encore parti s'envoie tout seul, même si personne ne rouvre l'application. C'est l'iPhone qui choisit l'heure.
public enum Relance {
    /// Une demi-minute, assez vite. Ou plusieurs minutes, plus tard, et seulement avec du réseau.
    public static let courte = "fr.numetikab.client.envoi", longue = "fr.numetikab.client.envois"

    /// L'application et la fenêtre « Partager » le demandent dès qu'un papier attend. S'il est parti entre-temps, il n'y a rien à faire.
    public static func demander() {
        let long = BGProcessingTaskRequest(identifier: longue)
        long.requiresNetworkConnectivity = true
        for demande in [BGAppRefreshTaskRequest(identifier: courte), long] { try? BGTaskScheduler.shared.submit(demande) }
    }
}
#endif
