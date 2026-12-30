import Noyau
import XCTest

/// Un client entre, envoie une facture, en retrouve une autre, donne son relevé et son ticket Z, puis demande ses quittances. GitHub le filme à chaque envoi.
nonisolated final class Parcours: Essai {
    @MainActor func testDuPremierEcranAuxQuittances() {
        continueAfterFailure = false
        application.launchArguments = ["-entree"]
        application.launch()

        // C'est bien vous ?
        attendre(3)
        toucher(Textes.Acces.entrer(.visage))
        attendre(2.6)

        // Trois factures du même fournisseur : une photo, une retrouvée, une photo.
        toucher("Primeurs Lacroix")
        attendre(1.6)
        toucher(Textes.Factures.uneSeulePhoto)
        photographier()
        toucher(Textes.Factures.pasLa)
        attendre(1.8)
        toucher(Textes.SansPapier.bouton(.dejaEnvoyee, collaborateur: "Claire"))
        attendre(3.2)
        toucher(Textes.Factures.uneSeulePhoto)
        photographier()
        attendre(1.6)

        // Chaque mois : le relevé de la banque, dans un fichier, et le ticket Z de la caisse, en photo.
        toucher("Lilas")
        attendre(1.6)
        toucher(Textes.Factures.choisirFichier)
        attendre(4.4)
        toucher(Textes.Envoi.terminer)
        attendre(1.4)
        toucher(Textes.Bilan.caisse)
        attendre(1.6)
        toucher(Textes.Factures.uneSeulePhoto)
        photographier()
        attendre(1.6)

        // L'année : douze quittances d'un seul mail.
        toucher("2026")
        attendre(2)
        toucher("Loyer")
        attendre(2)
        toucher(Textes.Bilan.envoyerMail)
        attendre(3)

        // Une question.
        application.tabBars.buttons["Claire"].tap()
        attendre(1.8)
        toucher("gaz")
        attendre(4)
    }

    @MainActor private func photographier() {
        attendre(2)
        toucher(Textes.Envoi.prendreLong)
        attendre(4.4)
        toucher(Textes.Envoi.terminer)
        attendre(1.4)
    }
}
