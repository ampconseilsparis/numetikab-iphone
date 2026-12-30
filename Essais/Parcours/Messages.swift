import Noyau
import XCTest

/// De vrais messages arrivent dans un iPhone simulé : sur l'écran d'accueil, sur l'écran verrouillé, dans l'application ouverte puis fermée.
/// `outils/messages.sh` les envoie, tels que le cabinet les écrit dans `Exemples/contrat-v1/avis.json`.
nonisolated final class Messages: XCTestCase {
    @MainActor private lazy var application = XCUIApplication()
    @MainActor private lazy var ecran = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private var numero = 0

    @MainActor func testDuMessageALaPage() throws {
        continueAfterFailure = false
        application.launchArguments = ["-messages"]
        application.launch()
        toucher(Textes.Acces.entrer(.visage))

        // Un premier papier part. Ensuite seulement, le robot demande quand rappeler les autres.
        toucher("Primeurs Lacroix")
        toucher(Textes.Factures.uneSeulePhoto)
        attendre(2)
        toucher(Textes.Envoi.prendreLong)
        toucher(Textes.Envoi.terminer)
        voir(Textes.Rappels.titre, application)
        attendre(1)
        photo("quand-le-rappeler")
        toucher(Textes.Rappels.valider)
        let oui = ecran.alerts.buttons.matching(NSPredicate(format: "label IN {'Autoriser', 'Allow'}")).firstMatch
        XCTAssert(oui.waitForExistence(timeout: 10), ecran.debugDescription)
        photo("la-question-de-l-iphone")
        oui.tap()
        attendre(1.5)

        // Sur l'écran d'accueil : il touche, et l'application s'ouvre sur la liste.
        XCUIDevice.shared.press(.home)
        attendre(2)
        let mois = voir(try envoyer("mois"), ecran)
        attendre(0.8)
        photo("ecran-d-accueil")
        mois.tap()
        XCTAssert(application.wait(for: .runningForeground, timeout: 10))
        voir("Lilas", application)
        photo("la-liste")

        // Sur l'écran verrouillé.
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        attendre(2)
        let manque = voir(try envoyer("manque"), ecran)
        attendre(1.5)
        photo("ecran-verrouille")
        manque.tap()
        XCTAssert(application.wait(for: .runningForeground, timeout: 10), ecran.debugDescription)

        // L'application est ouverte : pas de bandeau, le robot le dit.
        try envoyer("reponse")
        voir(Paroles.arrive(.reponse)?.texte ?? "", application)
        photo("dans-l-application")

        // L'application est fermée : la porte d'abord, puis la ligne dont parle le message.
        application.terminate()
        attendre(2)
        voir(try envoyer("reprendre"), ecran).tap()
        XCTAssert(application.wait(for: .runningForeground, timeout: 15))
        toucher(Textes.Acces.entrer(.visage))
        voir("Froid Express", application)
        attendre(1.5)
        photo("la-ligne")

        // « Prendre en photo », sans passer par la liste.
        application.terminate()
        attendre(2)
        let encore = voir(try envoyer("reprendre"), ecran)
        attendre(0.6)
        encore.press(forDuration: 1.4)
        let prendre = ecran.buttons[Textes.Notification.photo].firstMatch
        XCTAssert(prendre.waitForExistence(timeout: 10), ecran.debugDescription)
        attendre(1)
        photo("les-boutons")
        prendre.tap()
        XCTAssert(application.wait(for: .runningForeground, timeout: 15))
        toucher(Textes.Acces.entrer(.visage))
        XCTAssert(application.buttons.matching(NSPredicate(format: "label CONTAINS %@", Textes.Envoi.prendreLong)).firstMatch.waitForExistence(timeout: 10), application.debugDescription)
        attendre(1.5)
        photo("l-appareil-photo")
    }

    // MARK: Le Mac

    /// Le dossier partagé avec `outils/messages.sh`.
    private var boite: URL { URL(filePath: ProcessInfo.processInfo.environment["BOITE"] ?? "/tmp") }

    /// Écrit le nom d'un message, attend que le Mac l'ait envoyé, et rend son titre.
    @discardableResult
    private func envoyer(_ nom: String) throws -> String {
        let demande = boite.appending(path: "demande")
        try Data(nom.utf8).write(to: demande, options: .atomic)
        for _ in 0..<100 where FileManager.default.fileExists(atPath: demande.path()) { attendre(0.2) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: demande.path()), nom)
        struct Message: Decodable { var aps: [String: Contenu] }
        struct Contenu: Decodable {
            var title: String?
            init(from d: any Decoder) throws { title = try? d.container(keyedBy: Cle.self).decode(String.self, forKey: .title) }
            enum Cle: String, CodingKey { case title }
        }
        let fichier = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Exemples/contrat-v1/avis.json").standardizedFileURL
        let messages = try JSONDecoder().decode([String: Message].self, from: Data(contentsOf: fichier))
        return try XCTUnwrap(messages[nom]?.aps["alert"]?.title)
    }

    @MainActor private func photo(_ nom: String) {
        numero += 1
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: boite.appending(path: "\(numero)-\(nom).png"))
    }

    private func attendre(_ secondes: TimeInterval) { Thread.sleep(forTimeInterval: secondes) }

    /// Le premier élément dont le nom contient ces mots.
    @discardableResult
    @MainActor private func voir(_ mots: String, _ ou: XCUIApplication, line: UInt = #line) -> XCUIElement {
        let e = ou.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", mots)).firstMatch
        XCTAssert(e.waitForExistence(timeout: 12), mots + "\n" + ou.debugDescription, line: line)
        return e
    }

    @MainActor private func toucher(_ mots: String, line: UInt = #line) {
        let bouton = application.buttons.matching(NSPredicate(format: "label CONTAINS %@", mots)).firstMatch
        XCTAssert(bouton.waitForExistence(timeout: 12), mots + "\n" + application.debugDescription, line: line)
        bouton.tap()
    }
}
