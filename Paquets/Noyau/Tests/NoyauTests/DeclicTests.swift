import Noyau
import Testing

@Suite struct DeclicTests {
    @Test func laPremierePhotoPartDesQueLePapierEstNet() {
        var d = DeclicSeul(premier: true)
        #expect(!d.voir(0, a: 0))
        #expect(d.voir(1, a: 0.3))
    }

    @Test func leMemePapierNeSePrendPasDeuxFois() {
        var d = DeclicSeul(premier: false)
        #expect(!d.voir(0, a: 10))
        #expect(!d.voir(1, a: 10.3))
        // La main tremble : c'est toujours lui.
        #expect(!d.voir(0, a: 11))
        #expect(!d.voir(1, a: 11.4))
        // Il a changé de papier.
        #expect(!d.voir(0, a: 13))
        #expect(d.voir(1, a: 13.8))
    }

    @Test func leCompteReprendSurLeMemePapierTantQuIlNEstPasPris() {
        var d = DeclicSeul(premier: true)
        #expect(d.voir(1, a: 1))
        #expect(!d.voir(0, a: 1.2))
        #expect(d.voir(1, a: 1.5))
    }

    @Test func laMemePageDeuxFois() {
        let page = ["Froid Express", "Facture du 12 décembre 2026", "Entretien de la vitrine", "Total 284,17", "TVA 47,36"]
        let l = Lecture(nature: .facture, fournisseur: "Froid Express", jour: Jour(annee: 2026, mois: 12, jour: 12), montant: Montant(centimes: 28_417))
        #expect(Lecture.memePage(l, page, l, page.map { $0.uppercased() }))
        // Trop peu de mots pour être sûr.
        #expect(!Lecture.memePage(l, Array(page.prefix(2)), l, Array(page.prefix(2))))
        // Le mois suivant, presque tout est pareil.
        var suivante = l
        suivante.jour = Jour(annee: 2027, mois: 1, jour: 12)
        #expect(!Lecture.memePage(l, page, suivante, page))
        // La page 2 de la même facture.
        #expect(!Lecture.memePage(l, page, l, ["Froid Express", "Conditions de vente", "Garantie de deux ans", "Merci de votre visite", "Page 2"]))
    }
}
