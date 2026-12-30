import Ecrans
import Foundation
import Telephone

/// Ce que l'application branche en s'ouvrant : pour l'instant, la société d'exemple.
enum Depart {
    static func espace() -> Espace {
        #if targetEnvironment(simulator)
        return simule()
        #else
        // Sur un vrai iPhone : son appareil photo, son visage, ses messages. La société est inventée, et aucun mail ne part.
        var services = iphone
        services.ecrire = Services.demonstration.ecrire
        return Exemple.espace(appareil: AppareilPhoto(), porte: .confirmer, services: services)
        #endif
    }

    private static func simule() -> Espace {
        #if DEBUG
        // Le vrai appareil photo, sur un vrai iPhone, avec la société d'exemple.
        if CommandLine.arguments.contains("-appareil") { return Exemple.espace(appareil: AppareilPhoto(), porte: .confirmer, services: iphone) }
        // Les vrais messages de l'iPhone, avec la société d'exemple. Elle s'en souvient : un message peut l'ouvrir alors qu'elle est fermée.
        if CommandLine.arguments.contains("-messages") { UserDefaults.standard.set(true, forKey: "messages") }
        if UserDefaults.standard.bool(forKey: "messages") {
            var services = Services.demonstration
            services.rappeler = Rappels.poser
            services.permis = Rappels.permis
            return Exemple.espace(porte: .confirmer, services: services).0
        }
        #endif
        var services = Services.demonstration
        services.copier = Iphone.copier
        return Exemple.espace(porte: CommandLine.arguments.contains("-entree") ? .confirmer : .mail, services: services).0
    }

    /// Ce que fait un vrai iPhone : le visage, le mail, le rappel.
    static let iphone = Services(
        moyen: Iphone.moyen, reconnaitre: Iphone.reconnaitre, ecrire: Mail.ecrire,
        rappeler: Rappels.poser, permis: Rappels.permis, copier: Iphone.copier
    )
}
