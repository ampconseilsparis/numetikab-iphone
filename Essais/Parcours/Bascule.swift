import Noyau
import XCTest

/// Passer d'une rubrique à l'autre, ouvrir une page, un papier : la feuille blanche ne doit jamais sauter. Le film se regarde image par image.
nonisolated final class Bascule: Essai {
    @MainActor func testLaFeuilleNeSautePas() {
        continueAfterFailure = false
        application.launchArguments = ["-entree"]
        application.launch()
        attendre(3)
        toucher(Textes.Acces.entrer(.visage))
        attendre(2.6)
        let onglets = application.tabBars.buttons
        for _ in 0..<2 {
            for i in 0..<onglets.count {
                onglets.element(boundBy: i).tap()
                attendre(1.4)
            }
        }
        onglets.element(boundBy: 0).tap()
        attendre(1.4)
        toucher(Textes.Factures.nom(.releve))
        attendre(1.4)
        toucher(Textes.Factures.nom(.releve))
        attendre(1.4)
        toucher(String(Textes.Factures.dejaLa.dropFirst()))
        attendre(1.4)
        toucher("Moreau")
        attendre(2.4)
        toucher(Textes.fermer)
        attendre(2)
    }
}
