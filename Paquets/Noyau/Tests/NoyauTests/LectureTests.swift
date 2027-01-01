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

    // MARK: Tout un mois

    /// Un relevé dit sa période de bien des façons.
    @Test(arguments: [
        (["Période du 01/12/2026 au 31/12/2026", "Total des débits 12 480,00"], "2026-12-01", "2026-12-31"),
        (["Du 1er au 31 décembre 2026"], "2026-12-01", "2026-12-31"),
        (["Du 1er décembre au 31 décembre 2026"], "2026-12-01", "2026-12-31"),
        (["Du 5 décembre au 4 janvier 2027"], "2026-12-05", "2027-01-04"),
        (["Du 01/12/2026", "Au 31/12/2026"], "2026-12-01", "2026-12-31"),
        (["Solde au 30/11/2026 1 204,10", "Solde au 31/12/2026 2 310,44", "Edité le 03/01/2027"], nil, "2026-12-31"),
        (["Edité le 3 janvier 2027", "Décembre 2026"], "2026-12-01", "2026-12-31"),
        (["02/12/2026 CARTE 45,00", "09/12/2026 VIREMENT 120,00", "28/12/2026 CARTE 12,00", "03/01/2027"], nil, "2026-12-31"),
        (["RIEN DE LISIBLE"], nil, nil),
    ] as [([String], String?, String?)])
    func laPeriodeDUnReleve(_ suite: [String], _ debut: String?, _ fin: String?) {
        let l = Lecture(lignes: ["BANQUE DES LILAS", "RELEVE DE COMPTE N° 12"] + suite)
        #expect(l.nature == .releve)
        #expect(l.debut == debut.flatMap { Jour(lu: $0) } && l.jour == fin.flatMap { Jour(lu: $0) })
        // Un relevé n'a pas de total à lui.
        #expect(l.montant == nil && l.tva == nil)
    }

    @Test func leTicketZDuMois() {
        let l = Lecture(lignes: ["PIZZA SOLEIL", "12 rue des Lilas", "TICKET Z MENSUEL N° 0012", "Du 01/12/2026 au 31/12/2026", "Imprimé le 02/01/2027 10:12", "NB FACTURES 3",
                                 "TVA 10 % 2 938,16", "TOTAL TTC 32 319,80", "CARTE BANCAIRE 24 180,00", "ESPECES 8 139,80"], connus: connus)
        #expect(l.nature == .ticketZ && l.couvreUnMois)
        #expect(l.debut == Jour(annee: 2026, mois: 12, jour: 1) && l.jour == Jour(annee: 2026, mois: 12, jour: 31))
        #expect(l.montant == Montant(centimes: 3_231_980) && l.tva == Montant(centimes: 293_816))
        // Il porte le nom du client, pas celui d'un fournisseur.
        #expect(l.fournisseur == nil)
    }

    /// Sans période écrite, un ticket du mois sort le dernier soir, ou dans les semaines qui suivent.
    @Test(arguments: [("31/12/2026 23:50", 12), ("02/01/2027 10:12", 12), ("20/01/2027", 12), ("28/02/2026", 2), ("05/12/2026", 11)])
    func laClotureDuMois(_ sortie: String, _ mois: Int) {
        let l = Lecture(lignes: ["PIZZA SOLEIL", "CLOTURE MENSUELLE", sortie, "TOTAL TTC 32 319,80"])
        #expect(l.nature == .ticketZ && l.couvreUnMois && l.mois?.mois == mois && l.jour?.jour == Jour.fin(duMois: mois, 2026)?.jour)
    }

    @Test func leTicketZDUnSoir() {
        for titre in ["TICKET Z", "Z DE CAISSE", "RAPPORT Z N° 412", "CLOTURE JOURNALIERE", "N° Z : 412"] {
            let l = Lecture(lignes: ["PIZZA SOLEIL", titre, "05/12/2026 23:41", "TOTAL TTC 1 248,50"])
            #expect(l.nature == .ticketZ && !l.couvreUnMois, "\(titre)")
            #expect(l.jour == Jour(annee: 2026, mois: 12, jour: 5) && l.montant == Montant(centimes: 124_850), "\(titre)")
        }
    }

    /// Le ticket X n'est qu'un point en cours de route, et un achat peut porter un « Z » ou parler de caisse.
    @Test func ceQuiNEstPasUnTicketZ() {
        #expect(Lecture(lignes: ["PIZZA SOLEIL", "TICKET X", "05/12/2026 15:00", "TOTAL TTC 480,00"]).nature == .ticket)
        #expect(Lecture(lignes: ["LE VERGER", "19/12/2026", "TOTAL 64,80", "DONT TVA 5,5% 3,38", "CAISSE 003 TICKET 0142 Z 0412", "MERCI ET A BIENTOT"]).nature == .ticket)
        #expect(Lecture(lignes: ["LE VERGER", "19/12/2026", "TOTAL 64,80", "DONT TVA 5,5% 3,38", "N° Z 0412", "MERCI ET A BIENTOT"]).nature == .ticket)
        #expect(Lecture(lignes: ["CAISSES DU NORD", "FACTURE N° 88", "Réglage du ticket Z", "Module clôture de caisse", "Total TTC 240,00 €"]).nature == .facture)
    }

    @Test func unFournisseurInconnuSeLitQuandMeme() {
        let l = Lecture(lignes: ["Quincaillerie Lebon", "Ticket n° 0419", "11/01/2027", "Total 23,40 €"], connus: connus)
        #expect(l.fournisseur == "Quincaillerie Lebon")
        #expect(l.montant == Montant(centimes: 2_340))
        #expect(l.numero == "0419")
    }

    /// Avec des dizaines de fournisseurs attendus, le nom d'un autre se trouve parfois au milieu de la facture.
    @Test func leNomEstEnHaut() {
        let tous = connus + ["Total", "Point P", "Halles Moreau"]
        #expect(Lecture(lignes: ["Quincaillerie Lebon", "Ticket n° 0419", "11/01/2027", "Point de vente 2", "Vis 40 mm 23,40", "Total 23,40 €"], connus: tous).fournisseur == "Quincaillerie Lebon")
        #expect(Lecture(lignes: ["TOTAL", "STATION DU LAC", "11/01/2027 08:12", "SP95 32,10 L", "TOTAL TTC 58,90"], connus: tous).fournisseur == "Total")
        #expect(Lecture(lignes: ["Le Verger", "12 rue des Lilas", "93100 Valbourg", "Facture n° 88", "11/01/2027", "Livré avec Primeurs Lacroix", "Total TTC 64,80 €"], connus: tous).fournisseur == "Le Verger")
        #expect(Lecture(lignes: ["Facture", "11/01/2027", "Pizza Soleil", "12 rue des Lilas", "93100 Valbourg", "Total TTC 64,80 €", "Halles Moreau, SARL au capital de 8 000 €"], connus: tous).fournisseur == "Halles Moreau")
    }

    /// « 14 rue des Lilas » ne parle pas de la SCI des Lilas, même attendue.
    @Test func uneAdresseNEstPasUnNom() {
        let tous = connus + ["SCI des Lilas", "Place des Vins", "Halles Moreau"]
        let nom = { (lignes: [String]) in Lecture(lignes: lignes + ["Total TTC 64,80 €"], connus: tous).fournisseur }
        #expect(nom(["Garage Morin", "14 rue des Lilas", "93100 Valbourg", "Facture n° 88"]) == "Garage Morin")
        #expect(nom(["Garage Morin", "14bis, bd des Halles Moreau", "93100 Valbourg", "Facture n° 88"]) == "Garage Morin")
        #expect(nom(["Banque des Lilas", "3 quai du Nord", "Facture n° 88"]) == "Banque des Lilas")
        #expect(nom(["SCI DES LILAS 12 rue du Port", "Facture n° 88"]) == "SCI des Lilas")
        #expect(nom(["Place des Vins", "12 rue du Port", "Facture n° 88"]) == "Place des Vins")
        #expect(nom(["Facture 10234 Halles Moreau", "12 rue du Port"]) == "Halles Moreau")
    }

    /// Le bord du papier se lit comme un « 1 » collé au total. Le reste du papier dit la vérité, ou on ne touche à rien.
    @Test(arguments: [
        (["TICKET Z", "TOTAL TTC 13 822,40", "CARTE 3 180,40", "ESPECES 642,00", "dont TVA 20 % 637,07"], 382_240),
        (["TICKET Z", "TOTAL TTC 13 822,40", "CARTE 3 180,40", "ESPECES 642,00"], 382_240),
        (["Facture n° 88", "Total HT 150,00", "TVA 20 % 30,00", "Total TTC 1180,00"], 18_000),
        // Deux taux, un total écrit deux fois, rien pour vérifier : ce qui est lu reste.
        (["Facture n° 88", "TVA 5,5 % 11,19", "TVA 20 % 4,00", "Total TTC 1 238,60"], 123_860),
        (["Facture n° 88", "TVA 20 % 637,07", "Total TTC 13 822,40", "Net à payer 13 822,40"], 1_382_240),
        (["Facture n° 88", "Total TTC 1 240,00"], 124_000), (["Facture n° 88", "TVA 20 % 206,67", "Total TTC 1 240,00"], 124_000),
        (["Facture n° 88", "TVA 20 % 20,00", "Total TTC 120,00"], 12_000),
    ] as [([String], Int)])
    func leTotalSeVerifie(_ lignes: [String], _ centimes: Int) {
        #expect(Lecture(lignes: lignes).montant == Montant(centimes: centimes))
    }

    /// Un document se reconnaît à son titre. Ni date ni montant : sur un Kbis, ce sont ceux d'une naissance et d'un capital.
    @Test(arguments: [
        (["ASSURANCES DU PORT", "ATTESTATION D'ASSURANCE", "Responsabilité civile professionnelle", "Du 01/01/2027 au 31/12/2027", "Garantie 500 000,00 €"], .assurance),
        (["Greffe du tribunal de commerce", "Extrait Kbis", "EXTRAIT D'IMMATRICULATION PRINCIPALE AU REGISTRE DU COMMERCE ET DES SOCIETES", "Capital 8 000,00 €"], .kbis),
        (["REPUBLIQUE FRANCAISE", "CERTIFICAT D'IMMATRICULATION", "AB-123-CD"], .carteGrise),
        (["BANQUE DES LILAS", "Relevé d'identité bancaire", "IBAN FR76 0000"], .rib),
        (["Urssaf", "ATTESTATION DE VIGILANCE", "avis de situation"], .vigilance), (["Finances publiques", "Attestation de régularité fiscale", "avis"], .fiscale),
        (["Bail commercial", "Entre les soussignés", "Loyer annuel 14 400,00 €"], .bail), (["CONTRAT DE PRET", "Capital emprunté 30 000,00 €"], .pret),
        (["PASSEPORT"], .identite), (["Statuts", "Article 1"], .statuts), (["PROCES-VERBAL", "de l'assemblée générale"], .assemblee),
        (["Contrat de location longue durée", "Véhicule AB-123-CD"], .location), (["Attestation sur l'honneur"], .attestation),
    ] as [([String], SorteDeDocument)])
    func unDocument(_ lignes: [String], _ sorte: SorteDeDocument) {
        let l = Lecture(lignes: lignes, connus: connus)
        #expect(l.nature == .document && l.sorte == sorte && l.reconnue)
        #expect(l.montant == nil && l.jour == nil && l.tva == nil && l.fournisseur == Textes.Envoi.nom(sorte))
    }

    /// Une facture parle aussi d'un contrat, d'une attestation ou d'un RIB. Un loyer, une échéance se paient.
    @Test(arguments: [
        (["NORD ASCENSEURS", "FACTURE N° 88", "Contrat de maintenance 2027", "Total TTC 240,00 €"], .facture),
        (["Contrat de maintenance 2027", "TVA 20 % 40,00", "Total 240,00 €"], .ticket), (["LE VERGER", "RIB FR76 3000 4000 0100", "TOTAL 64,80"], .ticket),
        (["Cabinet du Port", "Note d'honoraires", "RIB", "FR76 3000 4000", "Total 240,00 €"], .ticket),
        (["AVIS DE CONTRAVENTION", "Procès-verbal n° 88", "Amende forfaitaire 90,00 €"], .ticket),
        (["AGENCE DU PARC", "AVIS D'ECHEANCE", "Bail commercial du 3 quai du Nord", "Loyer 1 200,00 €"], .ticket),
        (["MAISON VULCANO", "DEVIS N° 2027-014", "Contrat d'entretien", "Total TTC 9 800,00 €"], .devis),
        (["BANQUE DES LILAS", "RELEVE DE COMPTE", "RIB", "du 01/12/2026 au 31/12/2026"], .releve),
        (["FINANCES PUBLIQUES", "AVIS D'IMPOT", "CFE 2026", "Montant à payer 612,00 €"], .courrier),
    ] as [([String], Nature)])
    func cePapierNEstPasUnDocument(_ lignes: [String], _ nature: Nature) {
        let l = Lecture(lignes: lignes, connus: connus)
        #expect(l.nature == nature && (l.sorte == nil || nature == .courrier))
    }

    @Test(arguments: [
        ("Kbis", .kbis), ("Attestation d’assurance", .assurance), ("Assurance du véhicule", .assurance), ("Contrat de prêt et échéancier", .pret), ("Carte grise", .carteGrise),
        ("Avis de CFE", .cfe), ("Avis de taxe foncière", .fonciere), ("Pièce d’identité", .identite), ("Contrat de location", .location), ("Attestation de vigilance", .vigilance),
        ("RIB", .rib), ("Bail", .bail), ("Bail du 3 rue du Port", .bail), ("Photo de la vitrine", nil),
    ] as [(String, SorteDeDocument?)])
    func ceQueLeCabinetDemande(_ nom: String, _ sorte: SorteDeDocument?) {
        #expect(SorteDeDocument(demande: nom) == sorte)
    }

    @Test(arguments: [
        ("total ttc 1 240,00 €", [124_000]), ("tva 5,5 % 11,19", [1_119]), ("08/07/26 14:12", []), ("2 x 12,50 25,00", [1_250, 2_500]),
        ("08.07.26", []), ("45 €", [4_500]), ("tel 99 42 00 00 00", []), ("1.240,00", [124_000]), ("20 %", []),
    ])
    func lesSommesDUneLigne(_ ligne: String, _ centimes: [Int]) {
        #expect(Lecture.sommes(ligne).map(\.centimes) == centimes)
    }

    /// Un montant, ou le nom de ce qu'il est : c'est un papier de comptes. Sinon, c'est peut-être un livre.
    @Test(arguments: [
        (["LE VERGER", "TOTAL 64,80"], true), (["Froid Express", "Facture du 12 décembre 2026", "Page 1 sur 3"], true),
        (["BANQUE DES LILAS", "RELEVE DE COMPTE"], true), (["FINANCES PUBLIQUES", "Rappel de paiement", "CFE 2026"], true),
        (["Le jardin en hiver", "Chapitre premier"], false), (["Page 2 sur 3"], false), ([], false),
    ] as [([String], Bool)])
    func ceQuiEstReconnu(_ lignes: [String], _ reconnue: Bool) {
        #expect(Lecture(lignes: lignes).reconnue == reconnue)
    }

    @Test func unPapierVideNeDitRien() {
        let l = Lecture(lignes: [])
        #expect(l.absentes.count == 4 && l.fournisseur == nil && l.nature == .ticket)
    }
}
