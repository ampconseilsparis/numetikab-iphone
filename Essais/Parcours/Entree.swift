import Noyau
import XCTest

/// Le tout premier jour : son adresse, le code reçu par mail, son visage, et l'appareil photo l'attend.
nonisolated final class Entree: Essai {
    @MainActor func testDeLAdresseALAppareilPhoto() {
        continueAfterFailure = false
        application.launch()

        let adresse = application.textFields[Textes.Acces.mail]
        XCTAssert(adresse.waitForExistence(timeout: 20), application.debugDescription)
        adresse.tap()
        adresse.typeText(Textes.Acces.exemple)
        photo("adresse")
        toucher(Textes.Acces.recevoir)

        let code = application.textFields[Textes.Acces.code]
        XCTAssert(code.waitForExistence(timeout: 12), application.debugDescription)
        // Une autre adresse : la première porte revient, et elle sert encore.
        toucher(Textes.Acces.autreAdresse)
        XCTAssert(adresse.waitForExistence(timeout: 12), application.debugDescription)
        adresse.tap()
        adresse.typeText(Textes.Acces.exemple)
        toucher(Textes.Acces.recevoir)
        XCTAssert(code.waitForExistence(timeout: 12), application.debugDescription)
        code.tap()
        code.typeText("123456")

        voir(Textes.Acces.suivie(par: "Claire"), application)
        photo("c-est-vous")
        toucher(Textes.Acces.entrer(.visage))
        manquent(75, Textes.Accueil.achats)
        photo("dedans")
    }
}
