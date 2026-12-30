import Foundation
import Testing
@testable import Noyau

/// Une facture tient parfois sur deux, trois ou quatre pages : on les reconnaît, et elles n'en font qu'une.
struct PagesTests {
    private let connus = ["Primeurs Lacroix", "Froid Express"]
    private let premiere = ["PRIMEURS LACROIX", "FACTURE N° 1204", "Le 04/12/2026", "Tomates 12 kg 38,40", "Mozzarella 9 kg 80,10", "Total à reporter 118,50", "Page 1/3"]
    private let deuxieme = ["PRIMEURS LACROIX", "FACTURE N° 1204", "Report 118,50", "Basilic 2 kg 24,00", "Total à reporter 142,50", "Page 2/3"]
    private let derniere = ["PRIMEURS LACROIX", "FACTURE N° 1204", "Report 142,50", "Courgettes 60,91", "Total HT 203,41", "TVA 5,5 % 11,19", "Total TTC 214,60 €", "Page 3/3"]

    @Test(arguments: [
        ("Page 1/3", 1, 3), ("Page 1 sur 3", 1, 3), ("PAGE : 2 / 4", 2, 4), ("Page n° 1/2", 1, 2), ("Folio 2 de 3", 2, 3), ("Page 1", 1, nil), ("Facture 2612-204  Page 1/1", 1, 1),
        ("Page 45/60", 45, nil), ("Page 1 12/12/2026", 1, nil), ("Page 12/12/2026", nil, nil), ("Page 3/2", 3, nil), ("Nombre de pages 3", nil, nil), ("Page 0/3", nil, nil), ("12/12/2026", nil, nil), ("Page suivante", nil, nil),
    ] as [(String, Int?, Int?)])
    func leNumeroDeLaPage(_ ligne: String, _ numero: Int?, _ sur: Int?) {
        let folio = Lecture(lignes: [ligne]).folio
        #expect(folio.numero == numero && folio.sur == sur)
    }

    @Test(arguments: [("À reporter 512,30", true), ("Suite page suivante", true), ("Suite au verso", true), (".../...", true), ("… / …", true), ("Report 512,30", false), ("Total TTC 512,30", false)])
    func leDebutDUneSuite(_ ligne: String, _ suite: Bool) {
        #expect(Lecture(lignes: [ligne]).folio.suite == suite)
    }

    /// Le total d'un bout de facture n'est pas celui de la facture.
    @Test func leTotalEstAuBout() {
        let une = Lecture(lignes: premiere, connus: connus)
        #expect(une.folio == Folio(numero: 1, sur: 3, suite: true, sansTotal: true))
        let trois = Lecture(lignes: derniere, connus: connus)
        #expect(trois.folio == Folio(numero: 3, sur: 3) && trois.montant == Montant(centimes: 21_460))

        let tout = Lecture(pages: [premiere, deuxieme, derniere], connus: connus)
        #expect(tout.nature == .facture && tout.fournisseur == "Primeurs Lacroix" && tout.numero == "1204")
        #expect(tout.jour == Jour(annee: 2026, mois: 12, jour: 4))
        #expect(tout.montant == Montant(centimes: 21_460) && tout.tva == Montant(centimes: 1_119))
        #expect(tout.folio == Folio())
    }

    /// Un ticket n'a pas de deuxième page, et un relevé n'a pas de total.
    @Test func seuleUneFactureAttendSonTotal() {
        #expect(Lecture(lignes: ["LE VERGER", "POMMES 8,16"]).folio == Folio())
        #expect(Lecture(lignes: ["RELEVE DE COMPTE", "du 01/12/2026 au 31/12/2026", "Page 1/4"]).folio == Folio(numero: 1, sur: 4))
        #expect(Lecture(lignes: ["FACTURE 88", "Entretien 180,00"]).folio.sansTotal)
        #expect(!Lecture(lignes: ["FACTURE 88", "Net à payer 180,00"]).folio.sansTotal)
    }

    @Test(arguments: [
        ([], .rien), ([Folio()], .rien), ([Folio(numero: 1, sur: 1)], .rien), ([Folio(numero: 1, sur: 1, sansTotal: true)], .rien),
        ([Folio(numero: 1, sur: 3)], .page(2, sur: 3)), ([Folio(numero: 2, sur: 3)], .page(1, sur: 3)), ([Folio(numero: 1, sur: 3), Folio(numero: 3, sur: 3)], .page(2, sur: 3)),
        // La même page deux fois n'en fait pas deux.
        ([Folio(numero: 1, sur: 3), Folio(numero: 1, sur: 3), Folio(numero: 2, sur: 3)], .page(3, sur: 3)),
        // La deuxième ne dit pas son numéro : on compte.
        ([Folio(numero: 1, sur: 3), Folio()], .page(2, sur: 3)), ([Folio(numero: 1, sur: 3), Folio(), Folio(numero: 3, sur: 3)], .complet),
        ([Folio(suite: true)], .autre), ([Folio(suite: true), Folio()], .rien), ([Folio(sansTotal: true)], .total), ([Folio(sansTotal: true), Folio()], .rien),
        ([Folio(sansTotal: true), Folio(sansTotal: true)], .total),
    ] as [([Folio], Reste)])
    func ceQuiManque(_ folios: [Folio], _ reste: Reste) {
        #expect(Reste(apres: folios) == reste)
    }

    /// En rafale, les pages d'une même facture se retrouvent toutes seules.
    @Test func lesPagesSeSuivent() {
        let pages = [premiere, deuxieme, derniere].map { Lecture(lignes: $0, connus: connus) }
        #expect(pages[1].suit(pages[0]) && pages[2].suit(pages[1]))
        #expect(!pages[2].suit(pages[0]) && !pages[0].suit(pages[0]) && !pages[0].suit(pages[2]))
        // Même « Page 2/3 », mais pas la même facture.
        let autre = Lecture(lignes: ["FROID EXPRESS", "FACTURE N° 2612-204", "Page 2/3"], connus: connus)
        #expect(!autre.suit(pages[0]))
        // Sans numéro de page : elle disait « À reporter », ou il lui manquait son total.
        let debut = Lecture(lignes: ["FACTURE N° 88", "À reporter 90,00"]), fin = Lecture(lignes: ["Report 90,00", "Total TTC 180,00"])
        #expect(fin.suit(debut) && !debut.suit(fin))
        let sansTotal = Lecture(lignes: ["FACTURE N° 2088", "Entretien 90,00"]), avecTotal = Lecture(lignes: ["FACTURE N° 2088", "Total TTC 180,00"])
        #expect(avecTotal.suit(sansTotal) && !sansTotal.suit(avecTotal) && !fin.suit(sansTotal))
    }

    /// Le cabinet ne reçoit rien de tout cela : le papier part entier.
    @Test func leFolioNeVoyagePas() throws {
        let ecrit = try JSONEncoder().encode(Lecture(lignes: premiere, connus: connus)), relue = try JSONDecoder().decode(Lecture.self, from: ecrit)
        #expect(!String(decoding: ecrit, as: UTF8.self).contains("folio") && relue.folio == Folio() && relue.numero == "1204")
    }
}
