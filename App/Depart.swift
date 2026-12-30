import Demonstration
import Ecrans
import Foundation
import Noyau
import Telephone

/// Ce que l'application branche en s'ouvrant : pour l'instant, la société d'exemple.
enum Depart {
    static func espace() -> Espace {
        #if DEBUG
        if let i = CommandLine.arguments.firstIndex(of: "-ecran"), i + 1 < CommandLine.arguments.count, let ecran = Vitrine(rawValue: CommandLine.arguments[i + 1]) {
            return vitrine(ecran)
        }
        #endif
        let porte: Porte = CommandLine.arguments.contains("-entree") ? .confirmer : .mail
        return exemple(porte: porte).0
    }

    /// La société d'exemple. Elle vit le 13 janvier 2027, en début d'après-midi.
    private static func exemple(porte: Porte, fige: Bool = false) -> (Espace, AppareilExemple) {
        guard let dossier = Bundle.main.url(forResource: "Exemples", withExtension: nil), let scenario = try? Scenario(dossier: dossier),
              let courrier = try? Contrat.lire(Courrier.self, Data(contentsOf: dossier.appending(path: "contrat-v1/courrier.json"))),
              let source = try? SourceExemple(dossier: dossier, lenteur: fige ? 0 : 1, arret: fige ? .saisie : .rapprochee)
        else { fatalError("Exemples") }
        let papiers = Dictionary(uniqueKeysWithValues: scenario.papiers.map { ($0.paiement, $0.lecture) })
        let appareil = AppareilExemple(
            .init(papiers: papiers, ticketCarte: scenario.ticketCarte, factureRetrouvee: scenario.factureRetrouvee, courrier: courrier, stock: Montant(euros: 2340)),
            vite: fige
        )
        let maintenant = scenario.maintenant
        var services = Services.demonstration
        services.copier = Iphone.copier
        return (Espace(source: source, appareil: appareil, services: services, porte: porte, fige: fige, horloge: { maintenant }), appareil)
    }

    #if DEBUG
    private static func vitrine(_ ecran: Vitrine) -> Espace {
        let (espace, appareil) = exemple(porte: ecran.porte, fige: true)
        Task { await ecran.montrer(espace, appareil) }
        return espace
    }
    #endif
}
