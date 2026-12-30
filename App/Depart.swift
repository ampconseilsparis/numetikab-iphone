import Ecrans
import Foundation
import Telephone
import UIKit

/// Ce que l'application branche en s'ouvrant : pour l'instant, la société d'exemple.
enum Depart {
    /// Le cabinet inventé se souvient de ce qu'il a reçu : l'application peut se fermer, rien n'est redemandé.
    private static let memoire = URL.applicationSupportDirectory.appending(path: "cabinet.json")

    static func espace() -> Espace {
        if let adresse { return cabinet(adresse) }
        #if targetEnvironment(simulator)
        return simule()
        #else
        // Sur un vrai iPhone : son appareil photo, son visage, ses messages. La société est inventée, et aucun mail ne part.
        var services = iphone
        services.ecrire = Services.demonstration.ecrire
        return Exemple.espace(appareil: AppareilPhoto(), porte: .confirmer, services: services, memoire: memoire)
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
        let connu = CommandLine.arguments.contains("-entree"), garde = CommandLine.arguments.contains("-memoire")
        return Exemple.espace(porte: connu ? .confirmer : .mail, services: services, memoire: garde ? memoire : nil).0
    }

    /// Ce que fait un vrai iPhone : le visage, le mail, le rappel.
    static let iphone = Services(
        moyen: Iphone.moyen, reconnaitre: Iphone.reconnaitre, ecrire: Mail.ecrire,
        rappeler: Rappels.poser, permis: Rappels.permis, copier: Iphone.copier, ouvrir: PageWeb.ouvrir, finir: Iphone.finir
    )

    /// Le vrai cabinet. Vide tant qu'il n'ouvre pas l'application à ses clients : la société d'exemple prend sa place.
    private static let adresse: URL? = nil

    private static func cabinet(_ adresse: URL) -> Espace {
        let cles = ClesDeLaPuce(reconnu: Iphone.reconnu)
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let source = SourceCabinet(adresse: adresse, cles: cles, telephone: .init(nom: UIDevice.current.name, modele: UIDevice.current.model, version: version))
        return Espace(source: source, appareil: AppareilPhoto(), services: iphone, reserve: .commune, porte: cles.appareil == nil ? .mail : .confirmer)
    }
}
