import Noyau
import XCTest

/// Un client entre, envoie trois factures à la suite, une autre de trois pages, en fait retrouver une, donne son relevé et son ticket Z, puis demande ses quittances. GitHub le filme à chaque envoi.
nonisolated final class Parcours: Essai {
    @MainActor func testDuPremierEcranAuxQuittances() {
        continueAfterFailure = false
        application.launchArguments = ["-entree"]
        application.launch()

        // C'est bien vous ?
        attendre(3)
        toucher(Textes.Acces.entrer(.visage))
        attendre(2.6)

        // Trois factures à la suite : trois photos, et tout part d'un coup.
        toucher("Primeurs Lacroix")
        attendre(1.6)
        toucher(Textes.Factures.photos(3))
        attendre(2)
        for _ in 0..<3 {
            toucher(Textes.Envoi.prendreLong)
            attendre(1.9)
        }
        toucher(Textes.Envoi.terminer)
        attendre(4.4)
        toucher(Textes.Envoi.terminer)
        attendre(1.6)

        // Une facture de trois pages : le robot demande la suite, puis il termine tout seul.
        toucher("Froid Express")
        attendre(1.6)
        toucher(Textes.Factures.uneSeulePhoto)
        attendre(2)
        for _ in 0..<3 {
            toucher(Textes.Envoi.prendreLong)
            attendre(2.6)
        }
        attendre(3)
        toucher(Textes.Envoi.terminer)
        attendre(1.6)

        // Celle-là, il l'a déjà envoyée par mail : le robot la retrouve.
        toucher("du four")
        attendre(1.6)
        toucher(Textes.Factures.pasLa)
        attendre(1.8)
        toucher(Textes.SansPapier.bouton(.dejaEnvoyee, collaborateur: "Claire"))
        attendre(3.2)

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
