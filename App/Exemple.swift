import Demonstration
import Ecrans
import Foundation
import Noyau

/// La société d'exemple, prête à s'ouvrir. Elle vit le 13 janvier 2027, en début d'après-midi.
enum Exemple {
    /// L'appareil photo de la démonstration dessine ses papiers. `fige` : rien ne bouge, pour une photo. `memoire` : où le cabinet note ce qu'il reçoit.
    static func espace(porte: Porte, services: Services, fige: Bool = false, memoire: URL? = nil) -> (Espace, AppareilExemple) {
        let (dossier, scenario) = lire()
        guard let courrier = try? Contrat.lire(Courrier.self, Data(contentsOf: dossier.appending(path: "contrat-v1/courrier.json"))) else { fatalError("Exemples") }
        let pile = AppareilExemple.Pile(
            papiers: Dictionary(uniqueKeysWithValues: scenario.papiers.map { ($0.paiement, $0.lecture) }),
            ticketCarte: scenario.ticketCarte, factureRetrouvee: scenario.factureRetrouvee, courrier: courrier, stock: Montant(euros: 2340),
            pages: Dictionary(uniqueKeysWithValues: scenario.papiers.compactMap { p in p.pages.map { (p.paiement, $0) } }), demandes: scenario.demandes,
            beaucoup: fige ? try? Contrat.lire(Manque.self, Data(contentsOf: dossier.appending(path: "scenario/beaucoup.json"))) : nil
        )
        let appareil = AppareilExemple(pile, vite: fige)
        return (espace(appareil, dossier, scenario, porte: porte, services: services, fige: fige, memoire: memoire), appareil)
    }

    /// La même société, avec un vrai appareil photo.
    static func espace(appareil: any Appareil, porte: Porte, services: Services, memoire: URL? = nil) -> Espace {
        let (dossier, scenario) = lire()
        return espace(appareil, dossier, scenario, porte: porte, services: services, fige: false, memoire: memoire)
    }

    private static func espace(_ appareil: any Appareil, _ dossier: URL, _ scenario: Scenario, porte: Porte, services: Services, fige: Bool, memoire: URL?) -> Espace {
        guard let source = try? SourceExemple(dossier: dossier, lenteur: fige ? 0 : 1, arret: fige ? .saisie : .rapprochee, memoire: memoire) else { fatalError("Exemples") }
        let maintenant = scenario.maintenant
        return Espace(source: source, appareil: appareil, services: services, reserve: fige ? nil : Reserve.commune, porte: porte, fige: fige, horloge: { maintenant })
    }

    private static func lire() -> (URL, Scenario) {
        let dossier = Bundle.main.bundleURL.appending(path: "Exemples")
        guard let scenario = try? Scenario(dossier: dossier) else { fatalError("Exemples") }
        return (dossier, scenario)
    }
}
