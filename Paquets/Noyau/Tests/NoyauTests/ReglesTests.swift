import Testing
@testable import Noyau

struct MoisTests {
    @Test func leCompteEstBon() throws {
        let m = try Exemples.mois()
        #expect(m.attendus == 36 && m.reste == 7 && m.recus == 29 && m.expliques == 0 && !m.fini)
    }

    @Test func leRelevePuisLesPlusGros() throws {
        let m = try Exemples.mois()
        #expect(m.aEnvoyer.map(\.id) == ["banque", "caisse", "primeurs", "froid", "four"])
        #expect(m.duMois.map(\.id) == ["banque", "caisse"] && m.achats.map(\.id) == ["primeurs", "froid", "four"])
    }

    /// Deux banques qui portent le même nom restent deux lignes : il faut un relevé de chacune.
    @Test func uneLigneParBanque() {
        let f = { (id: String, n: Nature) in Fournisseur(id: id, nom: "Banque des Lilas", nature: n, ou: "", paiements: [Paiement(id: "p" + id)]) }
        #expect(Regroupement.ranger([f("z", .ticketZ), f("a", .releve), f("b", .releve)]).map(\.id) == ["a", "b", "z"])
    }

    /// Un mois ne se dit que si tous ses papiers en sont. Un document demandé n'en a pas.
    @Test func leMoisDesPapiers() throws {
        var m = try Exemples.mois()
        #expect(m.moisDesPapiers == 12)
        m.fournisseurs.append(Fournisseur(id: "kbis", nom: "Kbis", nature: .document, ou: "", paiements: [Paiement(id: "kbis")]))
        #expect(m.moisDesPapiers == 12)
        m.fournisseurs[0].paiements[0].jour = Jour(annee: 2026, mois: 11, jour: 30)
        #expect(m.moisDesPapiers == nil)
        m.fournisseurs[0].paiements[0].jour = Jour(annee: 2025, mois: 12, jour: 30)
        #expect(m.moisDesPapiers == nil)
        m.fournisseurs = []
        #expect(m.moisDesPapiers == nil)
    }

    @Test func memeNomMemeLigne() throws {
        let p = { (id: String, c: Int) in Paiement(id: id, jour: Jour(annee: 2026, mois: 12, jour: 4), montant: Montant(centimes: c)) }
        let f = { (id: String, nom: String, l: [Paiement]) in Fournisseur(id: id, nom: nom, nature: .facture, ou: "", paiements: l) }
        let rang = Regroupement.ranger([f("a", "Halles Moreau", [p("1", 100)]), f("b", "SARL HALLES MOREAU", [p("2", 200)]), f("c", "Autre", [p("3", 250)])])
        #expect(rang.map(\.id) == ["a", "c"])
        #expect(rang[0].paiements.map(\.id) == ["1", "2"])
        #expect(rang[0].montantManquant == Montant(centimes: 300))
    }

    /// Ce que le cabinet demande pour le dossier n'est pas un achat : tout en haut, une ligne chacun, même au nom d'un fournisseur.
    @Test func lesDocumentsDemandes() throws {
        var m = try Exemples.mois()
        let demande = { (id: String, nom: String) in Fournisseur(id: id, nom: nom, nature: .document, ou: "", paiements: [Paiement(id: id)]) }
        m.fournisseurs += [demande("kbis", "Kbis"), demande("bail", "Primeurs Lacroix"), demande("bail-2", "Primeurs Lacroix")]
        m.attendus += 3
        #expect(m.documents.map(\.id) == ["kbis", "bail", "bail-2"] && m.aEnvoyer.prefix(4).map(\.nature) == [.document, .document, .document, .releve])
        #expect(m.achats.map(\.id) == ["primeurs", "froid", "four"] && m.duMois.map(\.id) == ["banque", "caisse"])
        #expect(m.reste == 10 && m.recus == 29 && !m.queDesDocuments)
        for p in (m.duMois + m.achats).flatMap(\.manquants) { m.noter(.recu(papier: p.id), pour: p.id) }
        // La question du mois attend encore.
        #expect(m.reste == 3 && !m.queDesDocuments)
        m.question?.reponse = "Un achat"
        #expect(m.queDesDocuments && !m.fini)
        for d in m.documents { m.noter(.recu(papier: d.id), pour: d.id) }
        #expect(m.fini && !m.queDesDocuments)
        #expect(Motif.proposes(pour: .document) == [.dejaEnvoyee, .ouTrouver, .sansFacture])
    }

    @Test func chaqueReponseCompte() throws {
        var m = try Exemples.mois()
        m.noter(.recu(papier: "x"), pour: "primeurs-1")
        m.noter(.explique(.sansTicketZ), pour: "caisse-12")
        #expect(m.reste == 5 && m.recus == 30 && m.expliques == 1)
        #expect(m.aEnvoyer.map(\.id) == ["banque", "primeurs", "froid", "four"])
        for id in ["primeurs-2", "primeurs-3", "froid-1", "four-1", "releve-12"] { m.noter(.recu(papier: id), pour: id) }
        #expect(m.reste == 0 && m.recus == 35 && m.questionOuverte && !m.fini)
        m.question?.reponse = "Un achat"
        #expect(m.fini)
        m.noter(nil, pour: "caisse-12")
        #expect(m.reste == 1)
    }
}

struct BilanTests {
    @Test func soixanteQuatre() throws {
        let b = try Exemples.bilan()
        #expect(b.pourcentage == 64)
        #expect(b.facturesManquantes == 84)
        #expect(b.aFaire.count == 6)
    }

    @Test func laRouteVaAuBout() throws {
        var b = try Exemples.bilan()
        #expect(b.route.map(\.genre) == [.la, .prochain, .reste, .reste, .reste, .reste, .reste])
        #expect(abs((b.route.last?.fin ?? 0) - 1) < 0.000_1)
        for (a, c) in zip(b.route, b.route.dropFirst()) { #expect(a.fin == c.debut) }

        b.noter(.demande, pour: "loyer", a: nil)
        #expect(b.pourcentage == 64 && b.route[1].genre == .demande)
        b.noter(.recu, pour: "loyer")
        #expect(b.pourcentage == 82)
        for g in b.gestes { b.noter(.recu, pour: g.id) }
        #expect(b.fini && b.pourcentage == 100 && b.avancee == 1)
        #expect(b.route.map(\.genre) == [.la])
    }

    /// Cent pour cent se mérite : tant qu'un geste reste, on s'arrête à 99.
    @Test func jamaisCentAvantLaFin() throws {
        var b = try Exemples.bilan()
        for g in b.gestes.dropLast() { b.noter(.recu, pour: g.id) }
        b.petits = nil
        #expect(b.pourcentage == 99 && !b.fini)
    }

    @Test func sansDepenseRienNeCasse() throws {
        var b = try Exemples.bilan()
        b.total = .zero
        #expect(b.pourcentage == 0 && b.route.isEmpty)
        // Un pourcentage de rien ne se dit pas.
        #expect(Textes.Bilan.pret(b) == nil && Textes.Bilan.dit(b) == Textes.Bilan.titre(2026))
    }

    @Test func seulementDesPetitsTickets() throws {
        var b = try Exemples.bilan()
        b.gestes = []
        #expect(!b.fini)
        b.petits = nil
        #expect(b.fini)
    }
}

struct PasserOutreTests {
    @Test func onDitCeQuOnPerd() {
        let petite = PasserOutre.sansFacture(Montant(centimes: 124_000), collaborateur: "Claire")
        #expect(petite.map(\.genre) == [.perte, .perte, .rattrapage])
        let grosse = PasserOutre.sansFacture(Montant(centimes: 200_001), collaborateur: "Claire")
        #expect(grosse.map(\.genre) == [.perte, .perte, .perte])
        #expect(grosse[2].texte.contains("Claire regarde"))
        #expect(!PasserOutre.relecture(Montant(euros: 2_000)) && !PasserOutre.relecture(nil))
    }

    @Test func leStockEtLaCaisse() {
        #expect(PasserOutre.chiffres(stock: true, caisse: true, collaborateur: "Claire").count == 2)
        #expect(PasserOutre.chiffres(stock: false, caisse: true, collaborateur: "Claire").first?.texte.contains("espèces") == true)
    }

    @Test func toutPeutSeForcer() {
        for nature in [Nature.facture, .ticket, .ticketZ] {
            #expect(Motif.proposes(pour: nature).last?.passeOutre == true)
        }
        // Sauf le relevé : la banque le donne toujours.
        #expect(Motif.proposes(pour: .releve).isEmpty)
    }
}
