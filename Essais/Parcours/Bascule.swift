import Noyau
import XCTest

/// Ouvrir une pochette, passer à une autre, ouvrir une page, un papier : rien ne doit sauter, et l'appareil photo revient toujours. Le film se regarde image par image.
nonisolated final class Bascule: Essai {
    @MainActor func testRienNeSaute() {
        continueAfterFailure = false
        typealias T = Textes.Accueil
        application.launchArguments = ["-entree"]
        application.launch()
        attendre(3)
        toucher(Textes.Acces.entrer(.visage))
        attendre(2.6)
        for _ in 0..<2 {
            for pochette in [T.releves, T.achats, T.documents, T.cabinet] {
                toucher(pochette)
                attendre(1.4)
            }
        }
        // La toucher encore la referme.
        toucher(T.cabinet)
        attendre(1.6)
        // Les cartes, puis la photo.
        tirer(de: CGVector(dx: 0.35, dy: 0.795), a: CGVector(dx: 0.35, dy: 0.45))
        attendre(1.6)
        toucher(T.allerPhoto)
        attendre(1.6)
        // Une page par-dessus Achats, et la pochette dessous.
        toucher(T.achats)
        attendre(1.4)
        toucher(T.toutes)
        attendre(1.4)
        toucher(T.aEnvoyer)
        attendre(1.4)
        toucher("Halles Moreau", dansLaPage: true)
        attendre(1.6)
        toucher(T.achats)
        attendre(1.4)
        toucher("2026")
        attendre(1.4)
        toucher(T.achats)
        attendre(1.4)
        // Un relevé du mois d'avant, en entier.
        toucher(T.releves)
        attendre(1.4)
        toucher("Vite")
        attendre(2.4)
        toucher(Textes.fermer)
        attendre(2)
    }
}
