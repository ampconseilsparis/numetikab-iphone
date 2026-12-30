import Noyau
import XCTest

/// Un client entre, envoie une facture, en retrouve une autre et demande ses quittances. GitHub le filme à chaque envoi.
nonisolated final class Parcours: XCTestCase {
    @MainActor private lazy var application = XCUIApplication()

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

    /// Le temps, pour un œil, de voir ce qui vient de changer.
    private func attendre(_ secondes: TimeInterval) { Thread.sleep(forTimeInterval: secondes) }

    /// Touche le premier bouton dont le nom contient ces mots.
    @MainActor private func toucher(_ mots: String, file: StaticString = #filePath, line: UInt = #line) {
        let bouton = application.buttons.matching(NSPredicate(format: "label CONTAINS %@", mots)).firstMatch
        XCTAssert(bouton.waitForExistence(timeout: 8), mots + "\n" + application.debugDescription, file: file, line: line)
        bouton.tap()
    }
}
