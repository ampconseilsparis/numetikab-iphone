import Foundation
import Liaison
import UIKit

/// Le vrai cabinet. L'application et la fenêtre « Partager » l'appellent de la même façon.
enum Cabinet {
    private static let adresse = URL(string: "https://client.numetikab.fr")!

    static func source(_ cles: ClesDeLaPuce) -> SourceCabinet {
        // « 1.0 (57) » : le numéro de fabrication dit laquelle est sur ce téléphone.
        let ecrit = { (cle: String) in Bundle.main.infoDictionary?[cle] as? String ?? "" }
        let version = "\(ecrit("CFBundleShortVersionString")) (\(ecrit("CFBundleVersion")))"
        return SourceCabinet(adresse: adresse, cles: cles, telephone: .init(nom: UIDevice.current.name, modele: UIDevice.current.model, version: version))
    }
}
