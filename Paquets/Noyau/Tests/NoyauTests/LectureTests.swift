import Testing
@testable import Noyau

struct LectureTests {
    private let connus = ["Primeurs Lacroix", "Froid Express", "Le Verger"]

    @Test func uneFacture() {
        let l = Lecture(lignes: ["PRIMEURS LACROIX", "Fruits et légumes", "SIRET 123 456 789 00012", "N° TVA FR12123456789", "FACTURE N° 1204", "Le 04/12/2026",
                                 "Tomates 12 kg", "38,40", "Mozzarella 9 kg", "80,10", "Total HT", "203,41", "TVA 5,5 %", "11,19", "Total TTC", "214,60 €"], connus: connus)
        #expect(l.nature == .facture)
        #expect(l.fournisseur == "Primeurs Lacroix")
        #expect(l.jour == Jour(annee: 2026, mois: 12, jour: 4))
        #expect(l.montant == Montant(centimes: 21_460))
        #expect(l.numero == "1204")
        #expect(l.tva == Montant(centimes: 1_119))
        #expect(l.absentes.isEmpty)
    }

    /// La taxe se cache à toutes les places : à côté, dessous, entre le hors taxe et le total.
    @Test(arguments: [
        (["TVA 20 %", "35,77 €"], 3_577), (["Base HT  TVA  TTC", "178,83 35,77 214,60"], 3_577), (["Total HT 178,83 TVA 35,77 TTC 214,60"], 3_577),
        (["TVA 20 % 178,83 35,77"], 3_577), (["T.V.A. 20 % 35,77"], 3_577), (["TVA 5,5 % 11,19", "TVA 20 % 4,00"], 1_519),
        (["TVA 5,5 % 11,19", "TVA 20 % 4,00", "Total TVA 15,19"], 1_519), (["TVA non applicable, article 293 B du CGI", "180,00"], nil),
        (["Net à payer TVA comprise 64,80 €"], nil), (["TVA 20 %", "Total TTC 214,60"], nil), (["N° TVA FR12 123456789", "214,60"], nil),
    ] as [([String], Int?)])
    func laTaxe(_ lignes: [String], _ centimes: Int?) {
        #expect(Lecture(lignes: lignes).tva?.centimes == centimes)
    }

    /// Le ticket du terminal de carte prouve le paiement, pas l'achat.
    @Test func leTicketDeCarte() {
        let l = Lecture(lignes: ["CARTE BANCAIRE", "SANS CONTACT", "FROID EXPRESS", "93100 VALBOURG", "LE 08/07/26 A 14:12:07", "MONTANT", "1 240,00 EUR", "DEBIT", "TICKET CLIENT", "A CONSERVER"], connus: connus)
        #expect(l.nature == .ticketCarte)
        #expect(l.fournisseur == "Froid Express")
        #expect(l.montant == Montant(centimes: 124_000))
        #expect(l.jour == Jour(annee: 2026, mois: 7, jour: 8))
        #expect(l.absentes == [.numero, .tva])
    }

    /// Un ticket de caisse payé par carte reste un ticket de caisse : il porte la TVA.
    @Test func leTicketDeCaisse() {
        let l = Lecture(lignes: ["LE VERGER", "12 rue des Lilas", "19/12/2026 11:32", "POMMES 2,4 KG 8,16", "TOTAL 64,80", "DONT TVA 5,5% 3,38", "CARTE BANCAIRE 64,80", "MERCI ET A BIENTOT"], connus: connus)
        #expect(l.nature == .ticket)
        #expect(l.fournisseur == "Le Verger")
        #expect(l.montant == Montant(centimes: 6_480))
        #expect(l.tva == Montant(centimes: 338))
    }

    @Test func unCourrierDesImpots() {
        let l = Lecture(lignes: ["FINANCES PUBLIQUES", "Service des impôts", "Rappel de paiement", "CFE 2026", "Montant à payer 612,00 €", "Le 6 janvier 2027"])
        #expect(l.nature == .courrier)
        #expect(l.montant == Montant(euros: 612))
    }

    @Test func unReleveEtUnDevis() {
        #expect(Lecture(lignes: ["BANQUE DES LILAS", "RELEVE DE COMPTE", "du 01/12/2026 au 31/12/2026"]).nature == .releve)
        #expect(Lecture(lignes: ["BANQUE DES LILAS", "EXTRAIT DE COMPTE N° 12", "Solde au 31/12/2026"]).nature == .releve)
        #expect(Lecture(lignes: ["MAISON VULCANO", "DEVIS N° 2027-014", "Total TTC 9 800,00 €"]).nature == .devis)
    }

    @Test func unFournisseurInconnuSeLitQuandMeme() {
        let l = Lecture(lignes: ["Quincaillerie Lebon", "Ticket n° 0419", "11/01/2027", "Total 23,40 €"], connus: connus)
        #expect(l.fournisseur == "Quincaillerie Lebon")
        #expect(l.montant == Montant(centimes: 2_340))
        #expect(l.numero == "0419")
    }

    @Test(arguments: [
        ("total ttc 1 240,00 €", [124_000]), ("tva 5,5 % 11,19", [1_119]), ("08/07/26 14:12", []), ("2 x 12,50 25,00", [1_250, 2_500]),
        ("08.07.26", []), ("45 €", [4_500]), ("tel 99 42 00 00 00", []), ("1.240,00", [124_000]), ("20 %", []),
    ])
    func lesSommesDUneLigne(_ ligne: String, _ centimes: [Int]) {
        #expect(Lecture.sommes(ligne).map(\.centimes) == centimes)
    }

    @Test func unPapierVideNeDitRien() {
        let l = Lecture(lignes: [])
        #expect(l.absentes.count == 4 && l.fournisseur == nil && l.nature == .ticket)
    }
}
