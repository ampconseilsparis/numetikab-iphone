import Foundation
import Noyau

extension Reserve {
    /// Le même dossier pour l'application et pour la fenêtre « Partager » : ce que l'une garde, l'autre peut l'envoyer.
    static var commune: Reserve {
        let ensemble = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.fr.numetikab.client")
        return Reserve(dossier: (ensemble ?? .applicationSupportDirectory).appending(path: "Attente"))
    }
}
