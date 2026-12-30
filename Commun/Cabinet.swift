import Foundation
import Liaison
import UIKit

/// Le vrai cabinet. L'application et la fenêtre « Partager » l'appellent de la même façon.
enum Cabinet {
    private static let adresse = URL(string: "https://client.numetikab.fr")!

    static func source(_ cles: ClesDeLaPuce) -> SourceCabinet {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        return SourceCabinet(adresse: adresse, cles: cles, telephone: .init(nom: UIDevice.current.name, modele: UIDevice.current.model, version: version))
    }
}
