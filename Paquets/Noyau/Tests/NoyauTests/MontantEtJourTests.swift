import Testing
@testable import Noyau

struct MontantTests {
    @Test(arguments: [
        ("1 240,00 €", 124_000), ("1.240,00", 124_000), ("1240.5", 124_050), ("214,60 EUR", 21_460), ("45", 4_500),
        ("1 240 €", 124_000), ("-12,30", -1_230), ("12.345,67 euros", 1_234_567), ("0,99", 99),
    ])
    func seLit(_ texte: String, _ centimes: Int) {
        #expect(Montant(lu: texte)?.centimes == centimes)
    }

    @Test(arguments: ["", "€", "abc", "12.34.56", "1,2,3", "12h30", "08/07/26", ",50", "12,"])
    func neSInventePas(_ texte: String) {
        #expect(Montant(lu: texte) == nil)
    }

    @Test func sEcrit() {
        #expect(Montant(centimes: 124_000).complet == "1\u{a0}240,00\u{a0}€")
        #expect(Montant(centimes: 21_460).complet == "214,60\u{a0}€")
        #expect(Montant(centimes: 1_423_600).rond == "14\u{a0}236\u{a0}€")
        #expect(Montant(centimes: 12_240_000).rond == "122\u{a0}400\u{a0}€")
        #expect(Montant(centimes: 505).complet == "5,05\u{a0}€")
        #expect(Montant(centimes: -1_230).complet == "–\u{a0}12,30\u{a0}€")
        #expect(Montant(centimes: 11_950).rond == "120\u{a0}€")
    }
}

struct JourTests {
    @Test(arguments: [
        ("08/07/26", 2026, 7, 8), ("8.7.2026", 2026, 7, 8), ("2026-07-08", 2026, 7, 8), ("8 juillet 2026", 2026, 7, 8),
        ("08 JUIL 26", 2026, 7, 8), ("Le 1er décembre 2026 à Valbourg", 2026, 12, 1), ("DATE 19/12/26 14:12:07", 2026, 12, 19),
        ("14:12:07 le 19/12/2026", 2026, 12, 19), ("4 févr. 2027", 2027, 2, 4),
    ])
    func seLit(_ texte: String, _ annee: Int, _ mois: Int, _ jour: Int) {
        #expect(Jour(lu: texte) == Jour(annee: annee, mois: mois, jour: jour))
    }

    @Test(arguments: ["", "14:12:07", "31/02/2026", "1 240,00", "12 bis rue des Lilas", "8 jui 26", "99/99/99"])
    func neSInventePas(_ texte: String) {
        #expect(Jour(lu: texte) == nil)
    }

    @Test func sEcrit() throws {
        let jour = try #require(Jour(annee: 2026, mois: 12, jour: 1))
        #expect(jour.long == "1er\u{a0}décembre")
        #expect(jour.court == "1er\u{a0}déc.")
        #expect(jour.complet == "1er\u{a0}décembre\u{a0}2026")
    }

    @Test func compteLesJours() throws {
        let a = try #require(Jour(annee: 2026, mois: 12, jour: 31)), b = try #require(Jour(annee: 2027, mois: 1, jour: 13))
        #expect(b.depuis(a) == 13)
        #expect(a.depuis(b) == -13)
        let f = try #require(Jour(annee: 2028, mois: 2, jour: 28)), m = try #require(Jour(annee: 2028, mois: 3, jour: 1))
        #expect(m.depuis(f) == 2)
        #expect(Jour(annee: 2027, mois: 2, jour: 29) == nil)
    }

    @Test func lHeureSeDit() throws {
        let jour = try #require(Jour(annee: 2027, mois: 1, jour: 13))
        #expect(Moment(jour: jour, heure: 6, minute: 0).horloge == "6\u{a0}h")
        #expect(Moment(jour: jour, heure: 14, minute: 2).horloge == "14\u{a0}h\u{a0}02")
    }
}
