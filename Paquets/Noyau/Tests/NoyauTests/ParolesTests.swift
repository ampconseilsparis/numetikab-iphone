import Testing
@testable import Noyau

struct ParolesTests {
    private func net(_ p: Parole) -> String { p.texte.replacing("\u{a0}", with: " ") }

    @Test func leMoisSeResumeEnUnePhrase() throws {
        var m = try Exemples.mois()
        #expect(net(Paroles.mois(m, prenom: "Nadia")) == "Il me manque 7 papiers pour décembre.")
        for id in ["primeurs-1", "primeurs-2", "primeurs-3", "froid-1", "four-1", "releve-12"] { m.noter(.recu(papier: id), pour: id) }
        #expect(net(Paroles.mois(m, prenom: "Nadia")) == "Plus qu’un papier pour décembre !")
        m.noter(.explique(.sansTicketZ), pour: "caisse-12")
        #expect(net(Paroles.mois(m, prenom: "Nadia")) == "Plus qu’une question.")
        m.question?.reponse = "Un achat"
        #expect(net(Paroles.mois(m, prenom: "Nadia")) == "Tout y est. Merci Nadia !")
    }

    /// « pour décembre » ne se dit que si tout ce qui manque est de décembre.
    @Test func leMoisNeSeDitQueSIlEstVrai() throws {
        var m = try Exemples.mois()
        m.fournisseurs.append(Fournisseur(id: "banque-11", nom: "Banque des Lilas", nature: .releve, ou: "", paiements: [Paiement(id: "releve-11", jour: Jour.fin(duMois: 11, 2026))]))
        #expect(!m.queDuMois && net(Paroles.mois(m, prenom: "Nadia")) == "Il me manque 8 papiers.")
        for p in m.fournisseurs.flatMap(\.paiements) where p.id != "releve-11" { m.noter(.recu(papier: p.id), pour: p.id) }
        #expect(net(Paroles.mois(m, prenom: "Nadia")) == "Plus qu’un papier !")
        // Un papier demandé sans date n'est d'aucun mois.
        m.fournisseurs = [Fournisseur(id: "a", nom: "Le Verger", nature: .facture, ou: "", paiements: [Paiement(id: "a1"), Paiement(id: "a2")])]
        #expect(net(Paroles.mois(m, prenom: "Nadia")) == "Il me manque 2 papiers.")
    }

    /// Un seul s'écrit au singulier.
    @Test func unSeul() {
        let dit = { (s: String) in s.replacing("\u{a0}", with: " ") }
        #expect([0, 1, 2, 6].map { dit(Textes.Demandes.court($0, sur: 6)) } == ["0 papier prêt sur 6", "1 papier prêt sur 6", "2 papiers prêts sur 6", "6 papiers, tout est prêt"])
        #expect(dit(Textes.Factures.avancee(recus: 1, attendus: 7, sansVous: 0, expliques: 0)) == "1 papier reçu sur 7")
        #expect(dit(Textes.Factures.avancee(recus: 9, attendus: 36, sansVous: 5, expliques: 0)) == "9 papiers reçus sur 36, dont 5 sans vous")
        #expect(dit(Textes.Factures.avancee(recus: 9, attendus: 36, sansVous: 5, expliques: 1)) == "9 papiers reçus sur 36, 1 expliqué")
        #expect(dit(Textes.Factures.promesse(mois: 1, 1, sur: 7)) == "En janvier, 1 papier sur 7 viendra sans vous")
        #expect(dit(Textes.Bilan.manquaient(1, nil)) == "1 manquait" && dit(Textes.Bilan.manquaient(9, Montant(euros: 240))) == "9 manquaient, 240 €")
        #expect(net(Paroles.toutLu(1)) == "Votre facture y est." && net(Paroles.sansVous(1, mois: 12, encore: 3, aPrendre: 3)) == "En décembre, 1 papier est venu tout seul.")
    }

    /// Janvier en premier. L'année ne se dit que si elle n'est pas celle d'à côté.
    @Test func leTitreDUnMois() {
        let aujourdhui = Jour(annee: 2027, mois: 1, jour: 13), mois = { (a: Int, m: Int) in Jour(annee: a, mois: m, jour: 1) }
        func titres(_ liste: [Jour]) -> [String] {
            liste.indices.map { net(Parole(Textes.Pochettes.mois(liste[$0], aujourdhui: aujourdhui, apres: $0 > 0 ? liste[$0 - 1] : nil))) }
        }
        #expect(titres([mois(2026, 1), mois(2026, 2), mois(2026, 12), mois(2027, 1)]) == ["Janvier 2026", "Février", "Décembre", "Janvier 2027"])
        #expect(titres([mois(2026, 11), mois(2026, 12)]) == ["Novembre", "Décembre"])
        #expect(titres([mois(2025, 12), mois(2026, 1), mois(2026, 2)]) == ["Décembre 2025", "Janvier 2026", "Février"])
    }

    @Test func unFournisseurAuBonGenre() throws {
        let m = try Exemples.mois(), dit = { (id: String) in net(Paroles.fournisseur(m.fournisseurs.first { $0.id == id }!)) }
        #expect(dit("primeurs") == "Il en manque 3 chez Primeurs Lacroix.")
        #expect(dit("banque") == "Il me manque votre relevé de décembre.")
        #expect(dit("froid") == "Il n’en manque qu’une.")
        #expect(dit("caisse") == "Il me manque votre ticket Z de décembre.")
        let ticket = Fournisseur(id: "v", nom: "Le Verger", nature: .ticket, ou: "", paiements: [Paiement(id: "v1")])
        #expect(net(Paroles.fournisseur(ticket)) == "Il n’en manque qu’un.")
    }

    /// Un document que le cabinet demande n'est pas un papier de décembre.
    @Test func unDocumentDemande() throws {
        var m = try Exemples.mois(), f = Fournisseur(id: "kbis", nom: "Kbis", nature: .document, ou: "", paiements: [Paiement(id: "k")])
        m.fournisseurs.append(f)
        #expect(net(Paroles.mois(m, prenom: "Nadia")) == "Il me manque 8 papiers.")
        for p in (m.duMois + m.achats).flatMap(\.manquants) { m.noter(.recu(papier: p.id), pour: p.id) }
        #expect(net(Paroles.mois(m, prenom: "Nadia")) == "Il me manque un document.")
        m.question?.reponse = "Un achat"
        #expect(net(Paroles.mois(m, prenom: "Nadia")) == "Plus qu’un document, et tout y est !")
        #expect(net(Paroles.fournisseur(f)) == "Il me manque ce document.")
        f.paiements[0].etat = .explique(.sansFacture)
        #expect(Paroles.fournisseur(f) == Paroles.merci)
        f.paiements[0].etat = .recu(papier: "k")
        #expect(Paroles.fournisseur(f) == Paroles.documentRecu)
    }

    /// Dessous, pourquoi il le demande. Sinon, qui le demande. Et le dire ne fait pas peur.
    @Test func pourquoiCeDocument() {
        let simple = { (s: String) in s.replacing("\u{a0}", with: " ") }
        let sous = { (ou: String) in simple(Textes.Factures.pourquoi(Fournisseur(id: "a", nom: "Assurance", nature: .document, ou: ou, paiements: []), "Claire")) }
        #expect(sous("Celle que nous avons s’arrête le 30 janvier 2027. La nouvelle est chez votre assureur.") == "Celle que nous avons s’arrête le 30 janvier 2027")
        #expect(sous("Pour votre dossier de prêt.\nIl date de 2023.") == "Pour votre dossier de prêt" && sous("") == "Demandé par Claire")
        #expect(Textes.SansPapier.nom(.sansFacture, .document) == "Je n’en ai pas" && Textes.SansPapier.nom(.sansFacture, .facture) == "Je n’ai rien d’autre")
        #expect(simple(Textes.SansPapier.bouton(.sansFacture, .document, collaborateur: "Claire")) == "Prévenir Claire")
        #expect(simple(Textes.SansPapier.etat(.sansFacture, .document, collaborateur: "Claire")) == "Claire est au courant")
        #expect(simple(Textes.Questions.ouTrouver(.document, 12, chez: "Carte grise")) == "Où trouver « Carte grise » ?")
    }

    /// Redemandé, un papier dit d'abord pourquoi : dans la liste, la première phrase prend la place de la date.
    @Test func leMotDuCabinet() {
        let simple = { (s: String) in s.replacing("\u{a0}", with: " ") }
        var f = Fournisseur(id: "a", nom: "Froid Express", nature: .facture, ou: "Sur place.", paiements: [Paiement(id: "1", jour: jour("12/12/2026"), moyen: "par carte")])
        #expect(simple(Textes.Factures.sous(f, mois: 12)) == "Le 12 décembre, par carte")
        f.mot = "Il manque la page 2. C’est celle du total."
        #expect(Textes.Factures.sous(f, mois: 12) == "Il manque la page 2" && Textes.Factures.pourquoi(f, "Claire") == "Il manque la page 2")
        #expect(simple(Textes.Factures.ecrit("Claire")) == "Claire vous écrit" && simple(Textes.Factures.ecrit("Le cabinet")) == "Le cabinet vous écrit")
    }

    /// Une société sans responsable nommé : « Le cabinet » se lit bien partout où un prénom se lit.
    @Test(arguments: [
        ("Demandé par Le cabinet", "Demandé par le cabinet"), ("Dites-le à Le cabinet.", "Dites-le au cabinet."), ("Un mot de Le cabinet", "Un mot du cabinet"),
        ("Le cabinet est au courant.", "Le cabinet est au courant."), ("C’est noté. Le cabinet regarde.", "C’est noté. Le cabinet regarde."),
        ("Voilà Le cabinet", "Voilà le cabinet"), ("Bonjour !\nLe cabinet", "Bonjour !\nLe cabinet"), ("À Le cabinet de voir, dites-le à Le cabinet", "Au cabinet de voir, dites-le au cabinet"),
    ])
    func sansResponsable(_ ecrit: String, _ lu: String) {
        #expect(t(ecrit).replacing("\u{a0}", with: " ") == lu)
    }

    /// Un nombre reste avec son mot quand il finit la phrase, même devant un point d'interrogation.
    @Test func leNombreDeLaFin() {
        #expect(t("Celui reçu le 8 ?") == "Celui reçu le\u{a0}8\u{a0}?" && t("J’en vois 4, c’est tout") == "J’en vois\u{a0}4, c’est tout")
    }

    /// Une majuscule seule reste avec un mot : celui d'avant au milieu d'une phrase, celui d'après au début.
    @Test func laMajusculeSeule() {
        #expect(t("votre ticket Z de novembre") == "votre ticket\u{a0}Z de novembre" && t("2 tickets Z.") == "2\u{a0}tickets\u{a0}Z.")
        // Son nom s'écrit pareil, seul ou dans une phrase : l'écran et les essais le cherchent l'un par l'autre.
        #expect(Textes.Factures.nom(.ticketZ) == "Ticket\u{a0}Z" && Textes.Envoi.duMois(.ticketZ, 12).hasPrefix(Textes.Factures.nom(.ticketZ)))
        #expect(t("Bonjour ! À quelle adresse ?") == "Bonjour\u{a0}! À\u{a0}quelle adresse\u{a0}?" && t("chez La Lune et L’Est") == "chez La Lune et L’Est")
    }

    // MARK: Chaque mois, le relevé et le ticket Z

    private func jour(_ texte: String) -> Jour { Jour(lu: texte)! }
    private func papier(_ n: Nature, _ debut: String?, _ fin: String) -> Papier {
        Papier(id: "p", fournisseur: "Votre caisse", nature: n, debut: debut.map(jour), jour: jour(fin), montant: n == .ticketZ ? Montant(euros: 1_240) : nil, origine: .photo, suivi: [])
    }

    @Test func leRelevePlusieursMois() {
        let f = { (n: Nature, mois: [Int]) in Fournisseur(id: "f", nom: "Banque des Lilas", nature: n, ou: "", paiements: mois.map { Paiement(id: "\($0)", jour: Jour.fin(duMois: $0, 2026)) }) }
        let sous = { (f: Fournisseur) in Textes.Factures.resume(f, mois: 12).replacing("\u{a0}", with: " ") }
        #expect(sous(f(.releve, [11])) == "Banque des Lilas, tout novembre")
        #expect(sous(f(.releve, [11, 12])) == "Banque des Lilas, novembre et décembre")
        #expect(sous(f(.ticketZ, [10, 11, 12])) == "Depuis octobre" && Textes.Factures.genre(f(.releve, [11, 12])).hasPrefix("2"))
        #expect(net(Paroles.fournisseur(f(.ticketZ, [11, 12]))) == "Il me manque 2 tickets Z.")
    }

    // MARK: Depuis une autre application

    @Test func unFichierPorteSonNom() {
        #expect(Textes.Partage.nom("Facture_Lacroix  decembre.pdf") == "Facture Lacroix decembre")
        #expect(Textes.Partage.nom("releve.12.pdf") == "Releve.12" && Textes.Partage.nom("Contrat") == "Contrat")
        #expect(Textes.Partage.nom("IMG_0412.HEIC") == "Votre photo")
        // Un nom qui ne dit rien ne se montre pas.
        for sans in [nil, "", ".pdf", "8B1F3C52-0D3B-4B7A-9A55-5A8F0C1E7D21.pdf"] { #expect(Textes.Partage.nom(sans) == "Votre document") }
    }

    @Test func leTriSeDit() {
        var facture = papier(.facture, nil, "04/12/2026"), inconnu = papier(.document, nil, "13/01/2027")
        facture.fournisseur = "Primeurs Lacroix"
        facture.montant = Montant(centimes: 21_460)
        #expect(net(Paroles.trie(facture, "Claire")) == "Primeurs Lacroix, 214,60 €. C’est bien reçu.")
        #expect(net(Paroles.trie(papier(.releve, "01/12/2026", "31/12/2026"), "Claire")) == "Votre relevé de décembre. C’est bien reçu.")
        #expect(net(Paroles.trie(inconnu, "Claire")) == "Je ne sais pas ce que c’est. Claire regarde.")
        // Au bout de sa ligne : le robot le trie, puis la personne qui suit le dossier le regarde.
        inconnu.suivi = [Suivi(lieu: "")]
        #expect(Textes.Envoi.ou(inconnu) == "Je le trie")
        inconnu.etat = Textes.Partage.regarde("Claire")
        #expect(Textes.Envoi.ou(inconnu).replacing("\u{a0}", with: " ") == "Claire regarde" && !Textes.Envoi.estReconnu(inconnu))
        // C'était un Kbis : il est à sa place.
        (inconnu.fournisseur, inconnu.etat) = ("Kbis", Textes.Envoi.etape(.recue, .document))
        #expect(net(Paroles.trie(inconnu, "Claire")) == "Kbis. C’est bien reçu." && Textes.Envoi.ou(inconnu) == "Reçu")
    }

    @Test func ceuxQuiNePassentPas() {
        #expect(net(Paroles.sauf(1, pris: 0)) == "Ce fichier ne passe pas." && net(Paroles.sauf(2, pris: 0)) == "Ces fichiers ne passent pas.")
        #expect(net(Paroles.sauf(1, pris: 1)) == "J’en ai pris un. Celui-ci ne passe pas." && net(Paroles.sauf(2, pris: 4)) == "J’en ai pris 4. Les autres ne passent pas.")
    }

    @Test func leMauvaisMoisSeDit() {
        #expect(net(Paroles.autreMois(lu: jour("30/11/2026"), voulu: jour("31/12/2026"))) == "C’est celui de novembre. Il me faut décembre.")
        #expect(net(Paroles.autreMois(lu: jour("31/12/2025"), voulu: jour("31/12/2026"))) == "C’est celui de décembre 2025. Il me faut décembre.")
        let dit = { (debut: String?, fin: String) in net(Paroles.partiel(Lecture(nature: .releve, debut: debut.map(jour), jour: jour(fin)))) }
        #expect(dit(nil, "05/12/2026") == "C’est celui du 5 décembre. Il me faut tout le mois.")
        #expect(dit("01/12/2026", "15/12/2026") == "Il s’arrête au 15 décembre. Il me faut tout le mois.")
        #expect(dit("16/12/2026", "31/12/2026") == "Il commence le 16 décembre. Il me faut tout le mois.")
    }

    @Test func ceQuIlCouvre() {
        let quoi = { (p: Papier) in Textes.Envoi.quoi(p.nature, p.debut, p.jour).replacing("\u{a0}", with: " ") }
        let periode = { (p: Papier) in Textes.Envoi.periode(p.nature, p.debut, p.jour).replacing("\u{a0}", with: " ") }
        let mois = papier(.ticketZ, "01/12/2026", "31/12/2026"), soir = papier(.ticketZ, nil, "05/12/2026"), releve = papier(.releve, nil, "31/12/2026")
        #expect(quoi(mois) == "Ticket Z de décembre" && quoi(soir) == "Ticket Z du 5 décembre" && quoi(releve) == "Relevé de décembre")
        #expect(periode(mois) == "Du 1er au 31 décembre" && periode(soir) == "Le 5 décembre" && periode(releve) == "Jusqu’au 31 décembre")
        #expect(periode(papier(.releve, "05/11/2026", "05/12/2026")) == "Du 5 novembre au 5 décembre")
        #expect(net(Paroles.lus([mois])) == "Vos ventes de décembre." && net(Paroles.lus([soir])) == "Vos ventes du 5 décembre.")
        #expect(net(Paroles.lus([releve])) == "C’est bien celui de décembre.")
    }

    /// Le client sait d'avance quand on lui redemandera.
    @Test func laProchaineDemande() throws {
        var m = try Exemples.mois()
        let dit = { (m: MoisEnCours) in Textes.Factures.prochaine(m)?.replacing("\u{a0}", with: " ") }
        #expect(dit(m) == "Début février, je vous demanderai votre relevé et votre ticket Z de janvier.")
        m.fournisseurs.removeAll { $0.nature == .ticketZ }
        #expect(dit(m) == "Début février, je vous demanderai votre relevé de janvier.")
        m.fournisseurs.removeAll { $0.nature == .releve }
        #expect(dit(m) == nil)
        m.prochainsReleves = 2
        #expect(dit(m) == "Début février, je vous demanderai vos relevés de janvier.")
        // Une société toute neuve : rien n'est encore compté, il ne dit pas que tout y est.
        (m.fournisseurs, m.question, m.attendus) = ([], nil, 0)
        #expect(Paroles.mois(m, prenom: "Nadia") == Paroles.vide("Nadia"))
        m.attendus = 4
        #expect(net(Paroles.mois(m, prenom: "Nadia")) == "Tout y est. Merci Nadia !")
    }

    /// La TVA : son montant dès qu'on le sait. Sinon, seulement le dernier jour de la déclaration.
    @Test func laTvaQuiPart() throws {
        let g: Gestion = try Exemples.lire("contrat-v1/gestion.json")
        var e = try #require(g.argent?.prochaineTva)
        let dit = { (s: String) in s.replacing("\u{a0}", with: " ") }
        #expect(dit(Textes.Factures.tva(e, previent: true)) == "Votre TVA de décembre part le 25 janvier : 1 842 €. Je vous préviens la veille.")
        (e.nom, e.estime) = ("TVA du 4e trimestre", true)
        #expect(dit(Textes.Factures.tva(e, previent: false)) == "Votre TVA du 4e trimestre part le 25 janvier, environ 1 842 €.")
        #expect(dit(Textes.Factures.declaration(le: jour("30/04/2027"))) == "Votre déclaration de TVA part le 30 avril au plus tard.")
    }

    @Test func lAnneeGesteParGeste() throws {
        var b = try Exemples.bilan()
        let dit = { (b: BilanEnCours) in net(Paroles.bilan(b, collaborateur: "Claire", aujourdhui: jour("13/01/2027"))) }
        #expect(dit(b) == "84 factures à retrouver en six gestes.")
        for id in ["loyer", "halles", "primeurs"] { b.noter(.demande, pour: id) }
        #expect(dit(b) == "Plus que trois gestes.")
        for id in ["froid", "lave"] { b.noter(.demande, pour: id) }
        #expect(dit(b) == "Plus qu’un geste.")
        b.noter(.recu, pour: "stock")
        #expect(dit(b) == "Tout est demandé. La suite arrive sans vous.")
        for g in b.gestes { b.noter(.recu, pour: g.id) }
        #expect(dit(b) == "Tout y est. Claire fait votre bilan.")
        b.noter(.force, pour: "froid")
        #expect(dit(b) == "C’est complet. Claire fait votre bilan.")
        // L'année n'est pas finie : personne ne fait encore son bilan.
        #expect(net(Paroles.bilan(b, collaborateur: "Claire", aujourdhui: jour("13/10/2026"))) == "Tout y est, jusqu’à aujourd’hui.")
    }

    /// Rien n'est promis de ce qui dépend encore du client, et tout s'accorde.
    @Test func lAnneeDUnVraiClient() throws {
        var m: Manque = try Exemples.lire("contrat-v1/annee.json")
        let dit = { (m: Manque) in net(Paroles.bilan(m.bilan!, collaborateur: "Claire", aujourdhui: jour("13/01/2027"), seul: false)) }
        #expect(dit(m) == "Plus que deux gestes.")
        m.bilan?.noter(.recu, pour: "2026-froid-express")
        #expect(dit(m) == "Il me faut encore deux chiffres.")
        m.bilan?.noter(.recu, pour: "2026-chiffres")
        #expect(dit(m) == "Tout est demandé. Envoyez-moi leurs réponses.")
        m.bilan?.noter(.recu, pour: "2026-primeurs-lacroix")
        #expect(dit(m) == "Tout est demandé. La suite arrive sans vous.")
        let etat = { (g: Geste) in Textes.Bilan.etat(g, aujourdhui: jour("13/01/2027")).replacing("\u{a0}", with: " ") }
        var halles = try #require(m.bilan?.gestes.first)
        #expect(etat(halles) == "12 factures reçues sur 28")
        halles.recus = nil
        #expect(etat(halles) == "Fichier reçu, on le range")
        #expect(net(Paroles.stock(nil, le: m.bilan?.dernierJour)) == "Combien valait votre stock le 30 juin au soir ?")
        #expect(Textes.Bilan.repondre("") == nil && !Textes.Bilan.reponse(seul: false).contains("toute seule"))
        let puis = try #require(m.bilan?.puis)
        #expect(Textes.Bilan.puis(puis).replacing("\u{a0}", with: " ") == "Ensuite viendra 2027, avec 9 factures à retrouver.")
    }

    /// Pris sans réseau : le robot dit que c'est gardé, jamais que c'est reçu.
    @Test func ceQuiAttendLeReseau() throws {
        var m = try Exemples.mois()
        for p in m.fournisseurs.flatMap(\.paiements) { m.noter(.attend(envoi: p.id), pour: p.id) }
        #expect(net(Paroles.mois(m, prenom: "Nadia")) == "Tout est pris. Je l’envoie dès que je peux.")
        #expect(net(Paroles.garde(1, reseau: false)) == "Pas de réseau. Je le garde, il partira tout seul.")
        #expect(net(Paroles.garde(3, reseau: true)) == "Le cabinet ne répond pas. Je les garde, et je réessaie.")
    }

    /// Une seule fois par semaine, et jamais en plein service.
    @Test func leRappelTombeHorsDuService() {
        for r in Rappel.allCases {
            guard let heure = r.heure else { continue }
            #expect([15, 20].contains(heure), "\(r)")
        }
        #expect(Rappel.jamais.heure == nil)
        #expect(Textes.Rappels.nom(.lundi).replacing("\u{a0}", with: " ") == "Lundi à 15 h")
    }

    @Test func leViseur() {
        #expect(net(Paroles.viseur(.vise, nature: .facture)) == "Posez-la bien à plat.")
        #expect(net(Paroles.viseur(.vise, nature: .ticket)) == "Posez-le bien à plat.")
        #expect(net(Paroles.vois(4)) == "J’en vois 4, allez-y !")
        #expect(net(Paroles.vois(4, seul: true)) == "J’en vois 4. Ne bougez plus.")
        #expect(net(Paroles.jePrends(.facture)) == "Ne bougez plus, je la prends.")
        #expect(net(Paroles.jePrends(.releve)) == "Ne bougez plus, je le prends.")
    }

    @Test func lesLignesDeLaListe() throws {
        let m = try Exemples.mois(), sous = { (id: String) in Textes.Factures.resume(m.fournisseurs.first { $0.id == id }!, mois: m.mois).replacing("\u{a0}", with: " ") }
        #expect(sous("banque") == "Banque des Lilas, tout décembre")
        #expect(sous("primeurs") == "3 factures, les 4, 11 et 18 décembre")
        #expect(sous("froid") == "Le 12 décembre, par carte")
        #expect(sous("caisse") == "Tout décembre")
    }

    @Test func lesEspacesNeSeCoupentPas() {
        #expect(t("Bonjour ! 45 € à 6 h 05, 12 %.") == "Bonjour\u{a0}! 45\u{a0}€ à 6\u{a0}h\u{a0}05, 12\u{a0}%.")
        #expect(t("« Oui » ; non : si") == "«\u{a0}Oui\u{a0}»\u{a0}; non\u{a0}: si")
        #expect(t("28 heures et 6 hommes") == "28\u{a0}heures et 6\u{a0}hommes")
        #expect(t("J’en vois 4, allez-y !") == "J’en vois\u{a0}4, allez-y\u{a0}!")
        #expect(t("Il y en a 3 ou 12,5.") == "Il y en a 3\u{a0}ou\u{a0}12,5.")
        #expect(t("Bonjour ! À quelle adresse ?") == "Bonjour\u{a0}! À\u{a0}quelle adresse\u{a0}?")
        #expect(t("La TVA de mai") == "La TVA de mai")
        #expect(Typo.afficher("Allez-y, 1 312 € ?") == "Allez-\u{2060}y, 1\u{a0}312\u{a0}€\u{a0}?")
        #expect(Typo.afficher("C'est l'échéancier.") == "C’est l’échéancier.")
    }

    @Test func leMoisSeDitAvecSonArticle() {
        #expect(Textes.Factures.de(12) == "de décembre")
        #expect(Textes.Factures.de(4) == "d’avril")
        #expect(Textes.Factures.de(8) == "d’août")
        #expect(Textes.Factures.de(10) == "d’octobre")
    }
}
