import Noyau
import XCTest

/// Une facture prise dans Photos, puis un relevé pris dans Fichiers : « Partager », NumetiKab, et c'est parti. Rien d'autre à toucher.
/// `outils/partage.sh` les pose dans l'iPhone, et filme.
nonisolated final class Partage: Essai {
    @MainActor private lazy var ecran = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    @MainActor func testDePhotosPuisDeFichiers() {
        continueAfterFailure = false
        // Il est déjà entré une fois : « Partager » sait chez qui envoyer.
        entrer()
        manquent(75, Textes.Accueil.achats)
        manquent(2, Textes.Accueil.releves)

        let photos = ouvrir("com.apple.mobileslideshow")
        let images = photos.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'"))
        XCTAssert(images.firstMatch.waitForExistence(timeout: 15), photos.debugDescription)
        // La dernière prise est la dernière de la liste.
        // Selon l'iOS, Photos ne la dit pas touchable : on touche l'endroit où elle est.
        // Son mot d'accueil arrive parfois en retard, par-dessus : on le passe, et on touche à nouveau.
        repeat { images.element(boundBy: images.count - 1).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() } while passerLAccueil(photos)
        attendre(1.5)
        photo("photo-dans-photos")
        partager(photos, "photo")
        retrouver("photo", 74, Textes.Accueil.achats)

        let fichiers = ouvrir("com.apple.DocumentsApp")
        let releve = fichiers.cells.matching(NSPredicate(format: "label CONTAINS[c] 'releve'")).firstMatch
        // Fichiers s'ouvre sur les récents, sur les emplacements, ou directement dans l'iPhone.
        for ou in ["Explorer", "Parcourir", "iPhone"] where !releve.waitForExistence(timeout: 4) {
            let e = fichiers.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", ou)).firstMatch
            if e.exists, e.isHittable { e.tap() }
        }
        XCTAssert(releve.waitForExistence(timeout: 5), fichiers.debugDescription)
        releve.press(forDuration: 1.3)
        attendre(1)
        photo("fichier-dans-fichiers")
        partager(fichiers, "fichier")
        retrouver("fichier", 1, Textes.Accueil.releves)
        // C'était bien le relevé : la carte de la banque n'est plus là.
        XCTAssertFalse(application.buttons.matching(NSPredicate(format: "label CONTAINS 'Lilas'")).firstMatch.exists, application.debugDescription)
    }

    /// Le cabinet se souvient d'une ouverture à l'autre : le deuxième document s'ajoute au premier.
    @MainActor private func entrer() {
        application.launchArguments = ["-entree", "-memoire"]
        application.launch()
        toucher(Textes.Acces.entrer(.visage))
    }

    /// Une application de l'iPhone, une fois passés son mot d'accueil et sa question.
    @MainActor private func ouvrir(_ nom: String) -> XCUIApplication {
        let a = XCUIApplication(bundleIdentifier: nom)
        a.launch()
        for _ in 0..<3 where !passerLAccueil(a) { break }
        let question = ecran.alerts.buttons.firstMatch
        if question.waitForExistence(timeout: 2) { question.tap() }
        return a
    }

    /// Vrai s'il y en avait un.
    @MainActor private func passerLAccueil(_ a: XCUIApplication) -> Bool {
        let suite = a.buttons.matching(NSPredicate(format: "label IN {'Continuer', 'Continue'}")).firstMatch
        guard suite.waitForExistence(timeout: 5) else { return false }
        // Il peut s'effacer tout seul pendant qu'on le regarde.
        attendre(1)
        if suite.exists, suite.isHittable { suite.tap() }
        attendre(1)
        return true
    }

    /// « Partager », puis NumetiKab. La petite fenêtre prend, envoie et se referme toute seule.
    @MainActor private func partager(_ ou: XCUIApplication, _ nom: String) {
        let bouton = ou.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Partager'")).firstMatch
        XCTAssert(bouton.waitForExistence(timeout: 45), ou.debugDescription)
        bouton.tap()
        let nous = ou.descendants(matching: .any).matching(NSPredicate(format: "label == %@", Textes.application)).firstMatch
        // La liste met parfois une demi-minute à s'ouvrir sur un Mac chargé, et un menu encore en train de s'ouvrir ne prend pas l'appui : on recommence.
        for _ in 0..<2 where !ou.cells.matching(identifier: "shareCell").firstMatch.waitForExistence(timeout: 40) {
            if bouton.exists, bouton.isHittable { bouton.tap() }
        }
        for _ in 0..<7 where !(nous.waitForExistence(timeout: 3) && nous.isHittable) { glisser(ou) }
        attendre(0.6)
        photo(nom + "-la-liste-de-l-iphone")
        XCTAssert(nous.exists && nous.isHittable, ou.debugDescription)
        nous.tap()
        for i in 1...9 {
            photo(nom + "-\(i)")
            attendre(0.25)
        }
        // La liste de l'iPhone se ferme avec elle.
        for _ in 0..<40 where nous.exists { attendre(0.5) }
        XCTAssertFalse(nous.exists, ou.debugDescription)
        photo(nom + "-c-est-fini")
    }

    /// Les applications sont sur une ligne qui glisse : la nôtre est parfois plus à droite.
    @MainActor private func glisser(_ ou: XCUIApplication) {
        let voisine = ou.cells.matching(identifier: "shareCell").firstMatch
        XCTAssert(voisine.waitForExistence(timeout: 5), ou.debugDescription)
        let y = voisine.frame.midY, coin = ou.coordinate(withNormalizedOffset: .zero)
        coin.withOffset(CGVector(dx: 330, dy: y)).press(forDuration: 0.05, thenDragTo: coin.withOffset(CGVector(dx: 80, dy: y)))
    }

    /// NumetiKab rouverte : il est arrivé au cabinet, et il a trouvé sa place. Les phrases du robot passent trop vite pour l'essai, le film les montre.
    @MainActor private func retrouver(_ nom: String, _ reste: Int, _ pochette: String) {
        entrer()
        manquent(reste, pochette)
        photo(nom + "-a-sa-place")
    }
}
