import Foundation
import Noyau

/// Ce que l'application et la fenêtre « Partager » ont en commun sur l'iPhone : un dossier, et la clé qui envoie.
enum Ensemble {
    private static let trouve = (["group.fr.numetikab.client"] + permis).lazy.compactMap { nom in
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: nom).map { (nom: nom, dossier: $0) }
    }.first

    /// Vide si l'application est signée sans lui : elle garde tout pour elle.
    static var nom: String? { trouve?.nom }
    fileprivate static var dossier: URL { trouve?.dossier ?? .applicationSupportDirectory }

    /// Signée avec un autre certificat, pour un essai, l'application reçoit un autre dossier commun : son nom est dans le certificat.
    /// L'outil qui signe le pose souvent dans l'application seule : la fenêtre « Partager », rangée dedans, va l'y lire.
    private static var permis: [String] {
        let ici = Bundle.main.bundleURL, application = ici.deletingLastPathComponent().deletingLastPathComponent()
        return [ici, application].flatMap { groupes($0.appending(path: "embedded.mobileprovision")) }
    }

    private static func groupes(_ adresse: URL) -> [String] {
        guard let certificat = try? Data(contentsOf: adresse),
              let debut = certificat.range(of: Data("<?xml".utf8)), let fin = certificat.range(of: Data("</plist>".utf8)), debut.lowerBound < fin.upperBound,
              let contenu = try? PropertyListSerialization.propertyList(from: certificat[debut.lowerBound..<fin.upperBound], format: nil) as? [String: Any],
              let droits = contenu["Entitlements"] as? [String: Any] else { return [] }
        return (droits["com.apple.security.application-groups"] as? [String] ?? []).filter { !$0.contains("*") }
    }
}

extension Reserve {
    /// Ce que l'une garde, l'autre peut l'envoyer.
    static var commune: Reserve { Reserve(dossier: Ensemble.dossier.appending(path: "Attente")) }

    /// Ce qu'une version d'avant avait gardé à part, là où l'application ne regardait pas : elle l'enverra.
    static func reunir() {
        guard Ensemble.nom != nil else { return }
        let apart = Reserve(dossier: .applicationSupportDirectory.appending(path: "Attente"))
        for g in apart.papiers() where (try? commune.garder(g.envoi, g.depot, le: g.le)) != nil { apart.oublier(g.envoi.id) }
    }
}
