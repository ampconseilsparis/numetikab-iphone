import Noyau
import XCTest

/// Un client entre, envoie d'un coup quatre factures, dont une de trois pages, en fait retrouver une, donne son relevé et son ticket Z, puis demande ses quittances. GitHub le filme à chaque envoi.
nonisolated final class Parcours: Essai {
    @MainActor func testDuPremierEcranAuxQuittances() {
        continueAfterFailure = false
        application.launchArguments = ["-entree"]
        application.launch()

        // C'est bien vous ?
        attendre(3)
        toucher(Textes.Acces.entrer(.visage))
        attendre(2.6)

        // Trois factures d'une page, puis une de trois pages : le robot demande la suite, et quatre factures partent d'un coup.
        toucher(Textes.Factures.photo)
        attendre(2)
        for _ in 0..<6 {
            toucher(Textes.Envoi.prendreLong)
            attendre(2.4)
        }
        toucher(Textes.Envoi.envoyerLong(4, .facture))
        attendre(4.6)
        toucher(Textes.Envoi.terminer)
        attendre(1.6)

        // Celle-là, il l'a déjà envoyée par mail : le robot la retrouve.
        toucher("du four")
        attendre(1.6)
        toucher(Textes.Factures.pasLa)
        attendre(1.8)
        toucher(Textes.SansPapier.bouton(.dejaEnvoyee, .facture, collaborateur: "Claire"))
        attendre(3.2)

        // Chaque mois : le relevé de la banque, dans un fichier, et le ticket Z de la caisse, en photo.
        toucher("Lilas")
        attendre(1.6)
        toucher(Textes.Factures.choisirFichier)
        attendre(4.4)
        toucher(Textes.Envoi.terminer)
        attendre(1.4)
        toucher(Textes.Factures.nom(.ticketZ))
        attendre(1.6)
        toucher(Textes.Factures.photo)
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
        // Le robot prépare la réponse, le cabinet la relit.
        attendre(9)
    }

    @MainActor private func photographier() {
        attendre(2)
        toucher(Textes.Envoi.prendreLong)
        attendre(2.4)
        toucher(Textes.Envoi.envoyerLong(1, .facture))
        attendre(4.4)
        // C'est le dernier papier du mois : le bouton le dit.
        toucher(Textes.Envoi.derniere)
        attendre(1.4)
    }
}
