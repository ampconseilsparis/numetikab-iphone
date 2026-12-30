import Foundation
import Noyau

extension Reserve {
    /// Le même dossier pour l'application et pour la fenêtre « Partager » : ce que l'une garde, l'autre peut l'envoyer.
    static var commune: Reserve {
        let ensemble = (["group.fr.numetikab.client"] + groupes).lazy.compactMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }.first
        return Reserve(dossier: (ensemble ?? .applicationSupportDirectory).appending(path: "Attente"))
    }

    /// Signée avec un autre certificat, pour un essai, l'application reçoit un autre dossier commun : son nom est dans le certificat.
    private static var groupes: [String] {
        guard let certificat = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision").flatMap({ try? Data(contentsOf: $0) }),
              let debut = certificat.range(of: Data("<?xml".utf8)), let fin = certificat.range(of: Data("</plist>".utf8)), debut.lowerBound < fin.upperBound,
              let contenu = try? PropertyListSerialization.propertyList(from: certificat[debut.lowerBound..<fin.upperBound], format: nil) as? [String: Any],
              let droits = contenu["Entitlements"] as? [String: Any] else { return [] }
        return (droits["com.apple.security.application-groups"] as? [String] ?? []).filter { !$0.contains("*") }
    }
}
