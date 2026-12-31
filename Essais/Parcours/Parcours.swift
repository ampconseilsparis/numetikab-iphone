import Noyau
import XCTest

/// Un client entre, et l'appareil photo l'attend. Trois factures partent, puis une de trois pages. Il tire ses cartes, les balaie, en retourne une,
/// donne son relevé en fichier, touche une ligne jaune, montre son ticket Z et répond à la question. GitHub le filme à chaque envoi.
nonisolated final class Parcours: Essai {
    private typealias T = Textes.Accueil

    @MainActor func testDeLAppareilPhotoALaQuestion() {
        continueAfterFailure = false
        application.launchArguments = ["-entree"]
        application.launch()

        // C'est bien vous ?
        attendre(3)
        toucher(Textes.Acces.entrer(.visage))
        manquent(75, T.achats)
        attendre(2.4)

        // Trois factures : chacune part toute seule.
        for reste in [74, 73, 72] {
            toucher(T.prendre)
            manquent(reste, T.achats)
            attendre(1.8)
        }
        // La quatrième a trois pages : le robot demande la suite.
        for page in 1...3 {
            toucher(T.prendre)
            if page < 3 { voir(T.page(page + 1, sur: 3), application) }
            attendre(1.6)
        }
        manquent(71, T.achats)
        attendre(1.6)

        // Il tire la petite carte : elles s'ouvrent en grand.
        tirer(de: CGVector(dx: 0.35, dy: 0.795), a: CGVector(dx: 0.35, dy: 0.45))
        attendre(2)
        // Vers la gauche, plus tard. Vers la droite, « Je l'ai ».
        tirer(de: CGVector(dx: 0.6, dy: 0.4), a: CGVector(dx: 0.08, dy: 0.42))
        attendre(1.8)
        tirer(de: CGVector(dx: 0.4, dy: 0.4), a: CGVector(dx: 0.92, dy: 0.42))
        attendre(1.8)
        // La carte se retourne et demande pourquoi. Il se ravise.
        toucher(T.jeNeLaiPas(1))
        attendre(2.2)
        toucher(Textes.retour)
        attendre(1.4)

        // Le relevé, dans un fichier.
        toucher(T.releves)
        attendre(1.8)
        toucher(T.choisirPdf)
        manquent(1, T.releves)
        attendre(2.4)

        // Ses achats, fournisseur par fournisseur. Il en ouvre un : ses factures, mois par mois.
        toucher(T.achats)
        attendre(2.4)
        toucher("Halles Moreau", dansLaPage: true)
        attendre(2.6)
        toucher(T.achats)
        attendre(1.6)
        // Celle-là, il l'a déjà envoyée par mail : le robot la retrouve.
        toucher("du four", dansLaPage: true)
        attendre(1.8)
        toucher(Textes.Factures.pasLa, dansLaPage: true)
        attendre(1.8)
        toucher(Textes.SansPapier.bouton(.dejaEnvoyee, .facture, collaborateur: "Claire"))
        attendre(3.4)

        // Le ticket Z qu'il a promis.
        toucher(T.allerPhoto)
        attendre(2)
        toucher(T.prendre)
        voir(T.cEtaitPourQuoi, application)
        attendre(2.4)

        // La question.
        toucher(T.repondre)
        attendre(2)
        toucher("achat")
        attendre(2.4)
        toucher(T.allerPhoto)
        attendre(2.4)
        nePlusVoir(T.cEtaitPourQuoi)
    }
}
