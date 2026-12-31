import Ecrans
import Foundation
import Liaison
import Noyau
import Observation
import Telephone

/// Ce que l'application ouvre : le vrai cabinet, ou la société d'exemple. C'est la même porte, et l'adresse mail choisit.
@Observable
final class Depart {
    @ObservationIgnored private let _$observationRegistrar = Annonceur()

    private(set) var espace: Espace
    @ObservationIgnored private var enExemple = false

    init() {
        if let connue = Self.connue() {
            espace = connue
            enExemple = true
        } else {
            espace = Self.cabinet((try? Self.cles.appareil) == nil ? .mail : .confirmer)
            brancher()
        }
    }

    // MARK: Le vrai cabinet

    private static let cles = ClesDeLaPuce(ensemble: Ensemble.nom, reconnu: Iphone.reconnu)

    /// Qui est déjà entré n'a rien à toucher : son visage suffit.
    private static func cabinet(_ porte: Porte) -> Espace {
        Espace(source: Cabinet.source(cles), appareil: AppareilPhoto(), services: iphone, reserve: .commune, porte: porte, revient: porte == .confirmer)
    }

    /// Ce que fait un vrai iPhone : le visage, le mail, le rappel.
    static let iphone = Services(
        moyen: Iphone.moyen, reconnaitre: Iphone.reconnaitre, ecrire: Mail.ecrire,
        rappeler: Rappels.poser, permis: Rappels.permis, copier: Iphone.copier, ouvrir: PageWeb.ouvrir, partager: FeuilleDePartage.ouvrir, finir: Iphone.finir
    )

    private func brancher() {
        espace.versExemple = { [weak self] adresse in
            guard let self, adresse.lowercased() == Textes.Acces.exemple else { return false }
            enExemple = true
            espace = Self.exemple(.code(adresse))
            return true
        }
    }

    /// Il change d'adresse, ou il sort de la société d'exemple : la porte du cabinet revient.
    func revenir() {
        guard enExemple, espace.porte == .mail else { return }
        enExemple = false
        espace = Self.cabinet(.mail)
        brancher()
    }

    /// Il quitte l'application, peut-être pour partager un papier : la petite fenêtre saura chez qui l'envoyer.
    func preter() {
        guard !enExemple, (try? Self.cles.appareil) != nil, let ici = Reserve.commune.ici else { return }
        try? Self.cles.retenir(chez: ici)
    }

    // MARK: La société d'exemple

    /// Son cabinet se souvient de ce qu'il a reçu : l'application peut se fermer, rien n'est redemandé.
    private static let memoire = URL.applicationSupportDirectory.appending(path: "cabinet.json")

    #if targetEnvironment(simulator)
    /// Sur le Mac, l'appareil photo dessine ses papiers.
    private static func exemple(_ porte: Porte) -> Espace {
        var services = Services.demonstration
        services.copier = Iphone.copier
        return Exemple.espace(porte: porte, services: services, memoire: CommandLine.arguments.contains("-memoire") ? memoire : nil).0
    }

    /// Ce que demandent les essais. Vide : la porte, comme au premier jour.
    private static func connue() -> Espace? {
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
        return CommandLine.arguments.contains("-entree") ? exemple(.confirmer) : nil
    }
    #else
    /// Sur un vrai iPhone : son appareil photo, son visage, ses messages. La société est inventée, et aucun mail ne part.
    private static func exemple(_ porte: Porte) -> Espace {
        var services = iphone
        services.ecrire = Services.demonstration.ecrire
        return Exemple.espace(appareil: AppareilPhoto(), porte: porte, services: services, memoire: memoire)
    }

    /// Il y était la dernière fois, et n'est pas entré chez le vrai cabinet depuis.
    private static func connue() -> Espace? {
        guard (try? cles.appareil) == nil, Reserve.commune.ici?.societe == Societe.exemple else { return nil }
        return exemple(.confirmer)
    }
    #endif
}
