import Testing
@testable import Noyau

struct RapprochementTests {
    private func papier(_ nom: String?, _ centimes: Int?, _ jour: String? = nil, nature: Nature = .facture) -> Lecture {
        Lecture(nature: nature, fournisseur: nom, jour: jour.flatMap { Jour(lu: $0) }, montant: centimes.map(Montant.init(centimes:)))
    }

    private func liste() throws -> [Fournisseur] { try Exemples.mois().fournisseurs }

    @Test func leMemeMontantSuffitQuandToutConcorde() throws {
        let l = try liste()
        #expect(Rapprochement.chercher(papier("Primeurs Lacroix", 38_620, "11/12/2026"), dans: l) == .sur("primeurs-2"))
        // Le nom ne se lit pas, mais le montant et la date vont ensemble.
        #expect(Rapprochement.chercher(papier(nil, 28_417, "12/12/2026"), dans: l) == .sur("froid-1"))
        // Une facture datée d'un mois avant son paiement.
        #expect(Rapprochement.chercher(papier("Froid Express SARL", 28_417, "10/11/2026"), dans: l) == .sur("froid-1"))
    }

    @Test func dansLeDouteOnDemande() throws {
        let l = try liste()
        // Le montant est bon, mais le papier a plus de deux mois et le nom est autre.
        #expect(Rapprochement.chercher(papier("Autre maison", 28_417, "01/06/2026"), dans: l) == .aConfirmer(["froid-1"]))
        // Un ticket avec un pourboire : même fournisseur, même jour, montant voisin.
        #expect(Rapprochement.chercher(papier("Le Verger", 6_200, "19/12/2026", nature: .ticket), dans: l) == .aConfirmer(["verger-1"]))
    }

    @Test func deuxFoisLeMemeMontant() {
        let p = { (id: String, jour: Int) in Paiement(id: id, jour: Jour(annee: 2026, mois: 12, jour: jour), montant: Montant(euros: 50)) }
        let l = [Fournisseur(id: "a", nom: "Le Verger", nature: .facture, ou: "", paiements: [p("1", 4), p("2", 11)]),
                 Fournisseur(id: "b", nom: "Halles Moreau", nature: .facture, ou: "", paiements: [p("3", 4)])]
        #expect(Rapprochement.chercher(papier("Halles Moreau", 5_000), dans: l) == .sur("3"))
        #expect(Rapprochement.chercher(papier("Le Verger", 5_000, "11/12/2026"), dans: l) == .sur("2"))
        #expect(Rapprochement.chercher(papier("Le Verger", 5_000, "15/12/2026"), dans: l) == .aConfirmer(["1", "2"]))
        #expect(Rapprochement.chercher(papier(nil, 5_000), dans: l) == .aConfirmer(["1", "2", "3"]))
    }

    @Test func rienNeSInvente() throws {
        let l = try liste()
        #expect(Rapprochement.chercher(papier("Primeurs Lacroix", 999, "11/12/2026"), dans: l) == .inconnu)
        #expect(Rapprochement.chercher(papier("Primeurs Lacroix", nil), dans: l) == .inconnu)
    }

    @Test func unReleveVaALaBanque() throws {
        var l = try liste()
        #expect(Rapprochement.chercher(papier("Banque des Lilas", nil, nature: .releve), dans: l) == .sur("releve-12"))
        l.append(Fournisseur(id: "autre", nom: "Banque du Port", nature: .releve, ou: "", paiements: [Paiement(id: "releve-port")]))
        #expect(Rapprochement.chercher(papier("Banque du Port", nil, nature: .releve), dans: l) == .sur("releve-port"))
        #expect(Rapprochement.chercher(papier(nil, nil, nature: .releve), dans: l) == .aConfirmer(["releve-12", "releve-port"]))
    }

    @Test func unPapierDejaRecuNeSePrendPasDeuxFois() throws {
        var m = try Exemples.mois()
        m.noter(.recu(papier: "x"), pour: "froid-1")
        #expect(Rapprochement.chercher(papier("Froid Express", 28_417, "12/12/2026"), dans: m.fournisseurs) == .inconnu)
    }
}
