import Noyau
import XCTest

/// Ce que tous les essais savent faire : toucher, regarder, attendre, photographier.
nonisolated class Essai: XCTestCase {
    @MainActor lazy var application = XCUIApplication()
    private var numero = 0

    /// Le dossier que l'essai partage avec le Mac.
    var boite: URL { URL(filePath: ProcessInfo.processInfo.environment["BOITE"] ?? "/tmp") }

    /// Le temps, pour un œil, de voir ce qui vient de changer.
    func attendre(_ secondes: TimeInterval) { Thread.sleep(forTimeInterval: secondes) }

    @MainActor func photo(_ nom: String) {
        numero += 1
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: boite.appending(path: String(format: "%02d-", numero) + nom + ".png"))
    }

    /// Le premier élément dont le nom contient ces mots.
    @discardableResult
    @MainActor func voir(_ mots: String, _ ou: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let e = ou.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", mots)).firstMatch
        XCTAssert(e.waitForExistence(timeout: 12), mots + "\n" + ou.debugDescription, file: file, line: line)
        return e
    }

    /// Plus rien à l'écran ne porte ces mots.
    @MainActor func nePlusVoir(_ mots: String, file: StaticString = #filePath, line: UInt = #line) {
        let e = application.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", mots)).firstMatch
        XCTAssert(e.waitForNonExistence(timeout: 8), mots + "\n" + application.debugDescription, file: file, line: line)
    }

    /// Touche le premier bouton dont le nom contient ces mots. Dans une page ouverte, seulement parmi ceux de sa liste :
    /// les essais d'iOS 27 voient aussi la petite carte, cachée dessous, qui porte les mêmes mots.
    @MainActor func toucher(_ mots: String, dansLaPage: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        let boutons = dansLaPage ? application.scrollViews.buttons : application.buttons
        let bouton = boutons.matching(NSPredicate(format: "label CONTAINS %@", mots)).firstMatch
        XCTAssert(bouton.waitForExistence(timeout: 12), mots + "\n" + application.debugDescription, file: file, line: line)
        // Une page garde dessous le même bouton : c'est celui du dessus qui se touche.
        let tous = boutons.matching(NSPredicate(format: "label CONTAINS %@", mots)).allElementsBoundByIndex
        (tous.first(where: \.isHittable) ?? bouton).tap()
    }

    /// Une pochette, et combien de papiers y manquent. L'en-tête, lui, change dès que l'appareil voit un papier.
    @MainActor func manquent(_ n: Int, _ pochette: String) {
        voir(pochette + ", " + Textes.Accueil.pastille(n), application)
    }

    /// Tire une carte d'un point à l'autre de l'écran, comptés entre 0 et 1.
    @MainActor func tirer(de depart: CGVector, a arrivee: CGVector) {
        application.coordinate(withNormalizedOffset: depart).press(forDuration: 0.08, thenDragTo: application.coordinate(withNormalizedOffset: arrivee))
    }
}
