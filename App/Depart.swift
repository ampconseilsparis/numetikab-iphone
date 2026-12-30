import Ecrans
import Foundation
import Telephone

/// Ce que l'application branche en s'ouvrant : pour l'instant, la société d'exemple.
enum Depart {
    static func espace() -> Espace {
        #if DEBUG
        // Le vrai appareil photo, sur un vrai iPhone, avec la société d'exemple.
        if CommandLine.arguments.contains("-appareil") { return Exemple.espace(appareil: AppareilPhoto(), porte: .confirmer, services: iphone) }
        #endif
        var services = Services.demonstration
        services.copier = Iphone.copier
        return Exemple.espace(porte: CommandLine.arguments.contains("-entree") ? .confirmer : .mail, services: services).0
    }

    /// Ce que fait un vrai iPhone : le visage, le mail, le rappel.
    static let iphone = Services(moyen: Iphone.moyen, reconnaitre: Iphone.reconnaitre, ecrire: Mail.ecrire, rappeler: Rappels.poser, copier: Iphone.copier)
}
