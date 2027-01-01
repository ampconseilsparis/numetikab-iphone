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
        #expect(Rapprochement.chercher(papier("Froid Express", 28_000, "12/12/2026", nature: .ticket), dans: l) == .aConfirmer(["froid-1"]))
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
        #expect(Rapprochement.chercher(papier("Autre maison", nil), dans: l) == .inconnu)
    }

    /// Une carte grise n'a pas de paiement en face : aucune facture ne se range dessus.
    @Test func unDocumentNAttendPasDeFacture() throws {
        let demande = Fournisseur(id: "document-kbis", nom: "Kbis", nature: .document, ou: "", paiements: [Paiement(id: "k")])
        #expect(Rapprochement.chercher(papier("Kbis", 5_000, "11/12/2026"), dans: [demande]) == .inconnu)
        #expect(Rapprochement.chercher(papier("Primeurs Lacroix", 38_620, "11/12/2026"), dans: [demande] + (try liste())) == .sur("primeurs-2"))
    }

    private func demande(_ nom: String) -> Fournisseur { Fournisseur(id: "document-" + nom, nom: nom, nature: .document, ou: "", paiements: [Paiement(id: nom)]) }

    /// Un document rejoint ce que le cabinet demande : par ce qu'il est, puis par ce qu'il dit.
    @Test func unDocumentTrouveSaDemande() throws {
        let attestation = Lecture(lignes: ["ASSURANCES DU PORT", "ATTESTATION D'ASSURANCE", "Responsabilité civile professionnelle", "Garantie 284,17 €"])
        let camion = Lecture(lignes: ["Attestation d'assurance automobile", "Camion AB-123-CD"]), plan = Lecture(lignes: ["Attestation de conformité", "Hotte de la cuisine"])
        var l = [demande("Kbis"), demande("Attestation d’assurance")] + (try liste())
        #expect(Rapprochement.chercher(attestation, dans: l) == .sur("Attestation d’assurance"))
        #expect(Rapprochement.chercher(camion, dans: l + [demande("Assurance du camion")]) == .sur("Assurance du camion"))
        #expect(Rapprochement.chercher(plan, dans: l + [demande("Conformité de la hotte")]) == .sur("Conformité de la hotte"))
        // Rien ne l'attend, ou deux l'attendent autant : le cabinet le range. Jamais sur un achat, même de la même somme.
        #expect(Rapprochement.chercher(plan, dans: l) == .inconnu)
        #expect(Rapprochement.chercher(attestation, dans: l + [demande("Assurance des locaux"), demande("Assurance du camion")]) == .sur("Attestation d’assurance"))
        #expect(Rapprochement.chercher(attestation, dans: [demande("Assurance des locaux"), demande("Assurance du camion")]) == .inconnu)
        // « Je ne l'ai pas », et la voilà.
        l[1].paiements[0].etat = .explique(.sansFacture)
        #expect(Rapprochement.chercher(attestation, dans: l) == .sur("Attestation d’assurance"))
        // L'avis de CFE reste une lettre, sauf si le cabinet l'a demandé.
        let cfe = Lecture(lignes: ["FINANCES PUBLIQUES", "AVIS D'IMPOT", "CFE 2026", "Montant à payer 612,00 €"])
        #expect(Rapprochement.chercher(cfe, dans: l) == .inconnu && Rapprochement.chercher(cfe, dans: l + [demande("Avis de CFE")]) == .sur("Avis de CFE"))
    }

    private func chez(_ id: String, _ nom: String, _ jour: String, _ centimes: Int?, nature: Nature = .facture, numero: String? = nil, tva: Int? = nil, marques: Int = 2, etat: String? = nil) -> Papier {
        Papier(id: id, fournisseur: nom, nature: nature, jour: Jour(lu: jour)!, montant: centimes.map(Montant.init(centimes:)), tva: tva.map(Montant.init(centimes:)), numero: numero,
               origine: .photo, suivi: Array(repeating: Suivi(), count: marques), etat: etat)
    }

    /// La même facture, reprise en photo : elle ne part pas une deuxième fois.
    @Test func leMemePapierUneAutrePhoto() {
        let recu = [chez("g", "Garage Morin", "12/11/2026", 18_640, numero: "GM-2611-084", tva: 3_107)]
        var l = papier("GARAGE MORIN SARL", 18_640, "12/11/2026")
        #expect(Rapprochement.deja(l, parmi: recu, dans: []))
        l.numero = "2611-084"
        #expect(Rapprochement.deja(l, parmi: recu, dans: []))
        // Un autre numéro, une autre taxe, un autre jour, une autre nature : ce n'est pas elle.
        for autre in [{ $0.numero = "2611-085" }, { $0.tva = Montant(centimes: 1_000) }, { $0.jour = Jour(lu: "13/11/2026") }, { $0.montant = Montant(centimes: 18_650) }, { $0.nature = .ticket },
                      { $0.fournisseur = "Garage du Canal" }, { $0.fournisseur = nil }, { $0.montant = nil }, { $0.jour = nil }] as [(inout Lecture) -> Void] {
            var m = l
            autre(&m)
            #expect(!Rapprochement.deja(m, parmi: recu, dans: []))
        }
        // Le cabinet n'arrive pas à la lire : elle est attendue.
        #expect(!Rapprochement.deja(l, parmi: [chez("g", "Garage Morin", "12/11/2026", 18_640, etat: "À reprendre")], dans: []))
        // Deux comptes de la même banque ont le même nom et le même mois. Deux tickets Z, non.
        #expect(!Rapprochement.deja(papier("Banque des Lilas", nil, "30/11/2026", nature: .releve), parmi: [chez("r", "Banque des Lilas", "30/11/2026", nil, nature: .releve)], dans: []))
        #expect(Rapprochement.deja(papier(nil, 382_240, "30/11/2026", nature: .ticketZ), parmi: [chez("z", "Votre caisse", "30/11/2026", 382_240, nature: .ticketZ)], dans: []))
    }

    /// La même somme attend encore : on regarde si ce papier a déjà son paiement.
    @Test func laMemeSommeAttendEncore() {
        let novembre = papier("Loyer du Port", 120_000, "01/11/2026")
        func loyers(_ etat: EtatPaiement?, _ jours: [String] = ["03/11/2026", "03/12/2026"]) -> [Fournisseur] {
            var p = jours.enumerated().map { Paiement(id: "p\($0.offset)", jour: Jour(lu: $0.element), montant: Montant(euros: 1_200)) }
            p[0].etat = etat
            return [Fournisseur(id: "loyer", nom: "Loyer du Port", nature: .facture, ou: "", paiements: p)]
        }
        let recu = [chez("n", "Loyer du Port", "01/11/2026", 120_000)], paye = [chez("n", "Loyer du Port", "01/11/2026", 120_000, marques: 4)]
        // Celle de novembre est à sa place : elle ne vaut pas pour décembre.
        #expect(Rapprochement.deja(novembre, parmi: recu, dans: loyers(.recu(papier: "n"))))
        #expect(Rapprochement.deja(novembre, parmi: paye, dans: loyers(.explique(.perdue))))
        // Le cabinet l'a, mais la lui demande encore : elle repart, et sa ligne se règle.
        #expect(!Rapprochement.deja(novembre, parmi: recu, dans: loyers(nil)))
        // Deux fois la même somme le même jour : ce sont deux achats.
        #expect(!Rapprochement.deja(novembre, parmi: recu, dans: loyers(.recu(papier: "n"), ["03/11/2026", "03/11/2026"])))
    }

    /// Le total est froissé, mais le nom se lit : le client montre lequel.
    @Test func sansMontantOnDemandeLequel() throws {
        #expect(Rapprochement.chercher(papier("Primeurs Lacroix", nil), dans: try liste()) == .aConfirmer(["primeurs-1", "primeurs-2", "primeurs-3"]))
    }

    /// Avec toute l'année dans la liste, sa date écarte ce qui a été payé à une tout autre époque.
    @Test func sansMontantSaDateCompte() {
        let p = { (mois: Int, jour: Int) in Paiement(id: "m\(mois)", jour: Jour(annee: 2026, mois: mois, jour: jour), montant: Montant(euros: 50)) }
        let l = [Fournisseur(id: "f", nom: "Froid Express", nature: .facture, ou: "", paiements: [p(7, 8), p(10, 2), p(12, 12)])]
        #expect(Rapprochement.chercher(papier("Froid Express", nil, "12/12/2026"), dans: l) == .aConfirmer(["m12"]))
        #expect(Rapprochement.chercher(papier("Froid Express", nil, "01/09/2026"), dans: l) == .aConfirmer(["m10"]))
        // Aucun n'est dans les temps : il les voit tous.
        #expect(Rapprochement.chercher(papier("Froid Express", nil, "01/03/2026"), dans: l) == .aConfirmer(["m7", "m10", "m12"]))
    }

    /// Un loyer, un abonnement : la même somme chaque mois.
    @Test func laMemeSommeChaqueMois() {
        let mois = (1...12).compactMap { Jour(annee: 2026, mois: $0, jour: 5) }.map { Paiement(id: "l\($0.mois)", jour: $0, montant: Montant(euros: 180)) }
        let l = { (p: [Paiement]) in [Fournisseur(id: "four", nom: "Location du four", nature: .facture, ou: "", paiements: p)] }
        // Il ne manque que mai : la facture d'octobre n'est pas la bonne, même si le nom et la somme vont ensemble.
        #expect(Rapprochement.chercher(papier("Location du four", 18_000, "01/10/2026"), dans: l([mois[4]])) == .aConfirmer(["l5"]))
        // Payée quatre jours après : c'est octobre, pas novembre.
        #expect(Rapprochement.chercher(papier("Location du four", 18_000, "01/10/2026"), dans: l([mois[8], mois[9]])) == .sur("l10"))
        // Douze possibles : on n'en montre que quatre, les plus proches.
        #expect(Rapprochement.chercher(papier("Location du four", 18_000, "20/06/2026"), dans: l(mois)) == .aConfirmer(["l5", "l6", "l7", "l8"]))
        #expect(Rapprochement.chercher(papier("Location du four", 18_000), dans: l(mois)) == .aConfirmer(["l9", "l10", "l11", "l12"]))
    }

    /// Toute l'année attend : la facture de juin va au paiement de juin, sans rien demander.
    @Test func lAbonnementAvecTouteLAnnee() {
        let mois = (1...12).compactMap { Jour(annee: 2026, mois: $0, jour: 5) }.map { Paiement(id: "l\($0.mois)", jour: $0, montant: Montant(euros: 180)) }
        let l = [Fournisseur(id: "decembre", nom: "Location du four", nature: .facture, ou: "", paiements: [mois[11]]),
                 Fournisseur(id: "annee", nom: "Location du four", nature: .facture, ou: "", paiements: Array(mois.dropLast()))]
        #expect(Rapprochement.chercher(papier("Location du four", 18_000, "01/06/2026"), dans: l) == .sur("l6"))
        #expect(Rapprochement.chercher(papier("Location du four", 18_000, "28/11/2026"), dans: l) == .sur("l12"))
        // Sans date, ce sont les quatre derniers, même venus des deux listes.
        #expect(Rapprochement.chercher(papier("Location du four", 18_000), dans: l) == .aConfirmer(["l9", "l10", "l11", "l12"]))
    }

    /// Avec des centaines de paiements, la même somme se croise souvent : un autre nom ne se range pas là sans demander.
    @Test func laSommeDUnAutre() throws {
        let p = { (id: String, jour: Int, euros: Int) in Paiement(id: id, jour: Jour(annee: 2026, mois: 12, jour: jour), montant: Montant(euros: euros)) }
        let l = [Fournisseur(id: "a", nom: "Le Verger", nature: .facture, ou: "", paiements: [p("1", 4, 50)]),
                 Fournisseur(id: "b", nom: "Halles Moreau", nature: .facture, ou: "", paiements: [p("2", 5, 72)])]
        #expect(Rapprochement.chercher(papier("Halles Moreau", 5_000, "04/12/2026"), dans: l) == .aConfirmer(["1"]))
        // Un nom que personne n'attend : le même jour suffit, trois semaines d'écart non.
        #expect(Rapprochement.chercher(papier("Autre maison", 5_000, "02/12/2026"), dans: l) == .sur("1"))
        #expect(Rapprochement.chercher(papier("Autre maison", 5_000, "12/11/2026"), dans: l) == .aConfirmer(["1"]))
        #expect(Rapprochement.chercher(papier(nil, 5_000, "12/11/2026"), dans: l) == .sur("1"))
    }

    @Test func unReleveVaALaBanque() throws {
        var l = try liste()
        #expect(Rapprochement.chercher(papier("Banque des Lilas", nil, nature: .releve), dans: l) == .sur("releve-12"))
        l.append(Fournisseur(id: "autre", nom: "Banque du Port", nature: .releve, ou: "", paiements: [Paiement(id: "releve-port")]))
        #expect(Rapprochement.chercher(papier("Banque du Port", nil, nature: .releve), dans: l) == .sur("releve-port"))
        #expect(Rapprochement.chercher(papier(nil, nil, nature: .releve), dans: l) == .aConfirmer(["releve-12", "releve-port"]))
        // Une banque dont on n'a jamais entendu parler : le client confirme.
        #expect(Rapprochement.chercher(papier("Crédit du Canal", nil, "31/12/2026", nature: .releve), dans: try liste()) == .aConfirmer(["releve-12"]))
    }

    // MARK: Chaque mois, le relevé et le ticket Z

    private func mois(_ nature: Nature, _ nom: String, _ mois: [Int]) -> Fournisseur {
        Fournisseur(id: nom, nom: nom, nature: nature, ou: "", paiements: mois.map { Paiement(id: "\(nom)-\($0)", jour: Jour.fin(duMois: $0, 2026)) })
    }

    private func couvre(_ nature: Nature, _ debut: String?, _ fin: String, _ nom: String? = nil) -> Lecture {
        Lecture(nature: nature, fournisseur: nom, debut: debut.flatMap { Jour(lu: $0) }, jour: Jour(lu: fin))
    }

    @Test func chacunSonMois() {
        let l = [mois(.releve, "Lilas", [10, 11, 12]), mois(.releve, "Port", [12]), mois(.ticketZ, "Caisse", [11, 12])]
        #expect(Rapprochement.chercher(couvre(.releve, "01/11/2026", "30/11/2026", "Banque Lilas"), dans: l) == .sur("Lilas-11"))
        // Du 5 au 5, c'est le premier des deux mois.
        #expect(Rapprochement.chercher(couvre(.releve, "05/10/2026", "05/11/2026", "Lilas"), dans: l) == .sur("Lilas-10"))
        // Le nom ne se lit pas : deux banques attendent décembre, une seule attend novembre.
        #expect(Rapprochement.chercher(couvre(.releve, nil, "31/12/2026"), dans: l) == .aConfirmer(["Lilas-12", "Port-12"]))
        #expect(Rapprochement.chercher(couvre(.releve, nil, "30/11/2026"), dans: l) == .sur("Lilas-11"))
        // Un ticket Z porte le nom du client : il ne sert à rien, le mois suffit.
        #expect(Rapprochement.chercher(couvre(.ticketZ, "01/12/2026", "31/12/2026", "Pizza Soleil"), dans: l) == .sur("Caisse-12"))
    }

    @Test func leBonPapierDuMauvaisMois() {
        let l = [mois(.releve, "Lilas", [12]), mois(.ticketZ, "Caisse", [12])]
        #expect(Rapprochement.chercher(couvre(.releve, "01/11/2026", "30/11/2026", "Lilas"), dans: l) == .autreMois(["Lilas-12"]))
        #expect(Rapprochement.chercher(couvre(.ticketZ, "01/12/2025", "31/12/2025"), dans: l) == .autreMois(["Caisse-12"]))
        #expect(Rapprochement.chercher(couvre(.releve, "01/11/2026", "30/11/2026"), dans: [mois(.ticketZ, "Caisse", [12])]) == .inconnu)
    }

    /// Un ticket Z par soir : le premier se vérifie, les autres le rejoignent.
    @Test func leMoisEnMorceaux() {
        var l = [mois(.ticketZ, "Caisse", [12])]
        #expect(Rapprochement.chercher(couvre(.ticketZ, nil, "05/12/2026"), dans: l) == .partiel("Caisse-12"))
        #expect(Rapprochement.chercher(couvre(.releve, "01/12/2026", "15/12/2026"), dans: [mois(.releve, "Lilas", [12])]) == .partiel("Lilas-12"))
        for etat in [EtatPaiement.recu(papier: "p"), .attend(envoi: "e")] {
            l[0].paiements[0].etat = etat
            #expect(Rapprochement.chercher(couvre(.ticketZ, nil, "06/12/2026"), dans: l) == .sur("Caisse-12"))
            #expect(Rapprochement.chercher(couvre(.ticketZ, "01/12/2026", "31/12/2026"), dans: l) == .inconnu)
        }
    }

    /// Perdue hier, retrouvée aujourd'hui.
    @Test func laFactureRetrouvee() throws {
        var m = try Exemples.mois()
        m.noter(.explique(.perdue), pour: "froid-1")
        #expect(Rapprochement.chercher(papier("Froid Express", 28_417, "12/12/2026"), dans: m.fournisseurs) == .sur("froid-1"))
        #expect(Rapprochement.chercher(couvre(.releve, "01/12/2026", "31/12/2026", "Banque des Lilas"), dans: m.fournisseurs) == .sur("releve-12"))
    }

    @Test func unPapierDejaRecuNeSePrendPasDeuxFois() throws {
        var m = try Exemples.mois()
        m.noter(.recu(papier: "x"), pour: "froid-1")
        #expect(Rapprochement.chercher(papier("Froid Express", 28_417, "12/12/2026"), dans: m.fournisseurs) == .inconnu)
    }
}
