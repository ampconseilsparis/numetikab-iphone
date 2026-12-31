import Foundation
import Testing
@testable import Noyau

/// Ce que le client répond, et ce qui arrive : la même règle sur l'iPhone et chez le cabinet.
struct ReponseTests {
    private let le = Moment(jour: Jour(annee: 2027, mois: 1, jour: 13)!, heure: 14, minute: 2)
    private func dire(_ quoi: Reponse.Quoi) -> Reponse { Reponse(societe: "pizza-soleil", quoi: quoi, le: le) }
    private func papier(_ id: String) -> Papier {
        Papier(id: id, fournisseur: "Primeurs Lacroix", nature: .facture, jour: Jour(annee: 2026, mois: 3, jour: 8)!, origine: .photo, suivi: [])
    }
    private func depot(_ nature: Nature = .facture, paiement: String? = nil, geste: String? = nil, _ genre: Depot.Genre = .papier) -> Depot {
        Depot(genre: genre, lecture: Lecture(nature: nature), paiement: paiement, geste: geste)
    }

    @Test func leMoisSuitSesReponses() throws {
        var m = try Exemples.manque()
        m.appliquer(dire(.explique(paiement: "four-1", motif: .perdue)))
        #expect(m.mois?.reste == 6 && m.mois?.expliques == 1)
        m.appliquer(dire(.reprend(paiement: "four-1")))
        #expect(m.mois?.reste == 7)
        m.appliquer(dire(.question(id: "virement-600", choix: "Un achat")))
        m.appliquer(dire(.question(id: "une-autre", choix: "Un salaire")))
        #expect(m.mois?.question?.reponse == "Un achat")
        m.appliquer(dire(.confie(proposition: "delmas", oui: true)))
        #expect(m.mois?.encoreAPrendre == 10)
    }

    /// Ce qu'il a dit ne pas avoir se retrouve, avec sa réponse, et la ligne « Déjà là » le dit.
    @Test func ceQuIlNAPasSeRetrouve() throws {
        var m = try #require(try Exemples.manque().mois)
        let net = { (s: String) in s.replacing("\u{a0}", with: " ") }
        #expect(m.sansPapier.isEmpty && Textes.Factures.sousDejaLa(m) == Textes.Factures.dontSansVous(m.sansVous))
        m.noter(.explique(.perdue), pour: "four-1")
        m.noter(.explique(.personnelle), pour: "froid-1")
        #expect(Set(m.sansPapier.map(\.id)) == ["four-1", "froid-1"] && m.sansPapier.count == m.expliques)
        #expect(m.sansPapier.first { $0.id == "four-1" }?.motif == .perdue)
        // Chaque ligne ouvre la fiche où « Changer » l'attend.
        #expect(m.sansPapier.allSatisfy { d in Regroupement.ranger(m.fournisseurs).contains { $0.id == d.fournisseur.id && $0.paiements.contains(d.paiement) } })
        #expect(net(Textes.Factures.sousDejaLa(m)) == "Et 2 que vous n’avez pas")
        m.noter(nil, pour: "froid-1")
        #expect(m.sansPapier.map(\.id) == ["four-1"] && net(Textes.Factures.sousDejaLa(m)) == "Et 1 que vous n’avez pas")
        m.attendus = m.reste + m.expliques
        #expect(m.recus == 0 && net(Textes.Factures.sousDejaLa(m)) == "1 que vous n’avez pas")
    }

    /// Il a dit « je ne l'ai pas », et le papier est arrivé entre-temps.
    @Test func unPapierRecuLEmporte() throws {
        var m = try Exemples.manque()
        m.mois?.noter(.recu(papier: "p"), pour: "four-1")
        m.bilan?.noter(.recu, pour: "loyer")
        for r in [Reponse.Quoi.explique(paiement: "four-1", motif: .perdue), .reprend(paiement: "four-1"), .geste(id: "loyer", etat: .demande)] { m.appliquer(dire(r)) }
        m.attendre("e", depot(paiement: "four-1"))
        m.recevoir(.papier(papier("t")), depot(.ticketCarte, paiement: "four-1"))
        #expect(m.mois?.fournisseurs.flatMap(\.paiements).first { $0.id == "four-1" }?.etat == .recu(papier: "p"))
        #expect(m.bilan?.gestes.first { $0.id == "loyer" }?.etat == .recu)
    }

    @Test func lAnneeSuitSesReponses() throws {
        var m = try Exemples.manque()
        m.appliquer(dire(.geste(id: "loyer", etat: .demande)))
        #expect(m.bilan?.gestes.first?.etat == .demande && m.bilan?.gestes.first?.demandeLe == le)
        m.appliquer(dire(.sansPetits(annee: 2025)))
        #expect(m.bilan?.petits != nil)
        m.appliquer(dire(.sansPetits(annee: 2026)))
        #expect(m.bilan?.petits == nil)
        m.appliquer(dire(.chiffres(annee: 2025, stock: nil, caisse: nil)))
        #expect(m.bilan?.gestes.first { $0.genre == .chiffres }?.etat == nil)
        m.appliquer(dire(.chiffres(annee: 2026, stock: Montant(euros: 2_340), caisse: nil)))
        #expect(m.bilan?.gestes.first { $0.genre == .chiffres }?.etat == .force)
        m.appliquer(dire(.chiffres(annee: nil, stock: Montant(euros: 2_340), caisse: Montant(euros: 312))))
        #expect(m.bilan?.gestes.first { $0.genre == .chiffres }?.etat == .recu)
    }

    /// Il se ravise : le geste revient. Ce qui est arrivé, lui, ne se défait pas.
    @Test func ilSeRavise() throws {
        var m = try Exemples.manque()
        let etat = { (m: Manque, id: String) in m.bilan?.gestes.first { $0.id == id }?.etat }
        for (suite, attendu) in [(Geste.Suite.demande, Geste.Etat.demande), (.force, .force)] {
            m.appliquer(dire(.geste(id: "loyer", etat: suite)))
            #expect(etat(m, "loyer") == attendu)
            m.appliquer(dire(.geste(id: "loyer", etat: .reprend)))
            #expect(etat(m, "loyer") == nil && m.bilan?.gestes.first?.demandeLe == nil)
        }
        m.bilan?.ranger("halles")
        m.appliquer(dire(.geste(id: "halles", etat: .demande)))
        m.appliquer(dire(.geste(id: "halles", etat: .reprend)))
        #expect(etat(m, "halles") == .lecture)
        m.bilan?.noter(.recu, pour: "halles")
        m.appliquer(dire(.geste(id: "halles", etat: .force)))
        #expect(etat(m, "halles") == .recu)
    }

    /// Le fichier est arrivé, mais personne ne l'a lu : aucune facture n'est comptée, et il n'y a plus rien à faire.
    @Test func unFichierArrivePasEncoreLu() throws {
        var m = try Exemples.manque()
        let avant = m.bilan!.pourcentage, recu: FichierLu = try Exemples.lire("contrat-v1/fichier-recu.json")
        m.recevoir(.fichier(recu), depot(geste: "halles", .annee))
        let g = m.bilan!.gestes.first { $0.id == "halles" }!
        #expect(g.etat == .lecture && g.recus == nil && g.manquent == 28)
        #expect(m.bilan!.pourcentage == avant && m.bilan!.demandes.map(\.id) == ["halles"] && !m.bilan!.aFaire.contains(g))
        #expect((recu + recu).pages == 68)
    }

    /// Un exercice de juillet à juin : chaque facture tombe dans son mois, et dans la bonne année.
    @Test func lExerciceDecale() throws {
        var m: Manque = try Exemples.lire("contrat-v1/annee.json")
        let b = m.bilan!, jour = { (a: Int, mois: Int) in Jour(annee: a, mois: mois, jour: 4)! }
        #expect(b.dernierJour == Jour(annee: 2026, mois: 6, jour: 30) && b.lettres.joined() == "JASONDJFMAMJ")
        #expect(b.rang(jour(2025, 7)) == 0 && b.rang(jour(2025, 12)) == 5 && b.rang(jour(2026, 1)) == 6 && b.rang(jour(2026, 6)) == 11)
        #expect(b.rang(jour(2026, 7)) == nil && b.rang(jour(2025, 6)) == nil)
        #expect(b.termine(jour(2026, 7)) && !b.termine(jour(2026, 6)))
        var octobre = papier("o")
        octobre.jour = jour(2025, 10)
        m.recevoir(.papier(octobre), depot(geste: "2026-primeurs-lacroix"))
        #expect(m.bilan!.gestes[1].parMois[3] == 0 && m.bilan!.gestes[1].recus == 1)
    }

    @Test func unChiffreRepresParAbsenceVoyage() throws {
        for r in [Reponse.Quoi.chiffres(annee: 2026, stock: nil, caisse: Montant(euros: 312)), .question(id: "q", choix: nil), .sansPetits(annee: 2026), .message(id: "m", texte: "Un Kbis ?")] {
            let relue = try Contrat.lire(Reponse.self, Contrat.ecrire(dire(r)))
            #expect(relue == dire(r))
        }
    }

    /// Dix-sept factures : une photo n'en règle qu'une.
    @Test func ilLesFautToutes() throws {
        var m = try Exemples.manque()
        let g = { (m: Manque) in m.bilan!.gestes.first { $0.id == "primeurs" }! }, avant = m.bilan!.pourcentage
        let mars = try #require(g(m).paiements?.first { $0.jour?.mois == 3 }?.montant), enMars = g(m).parMois[2]
        m.recevoir(.papier(papier("p1")), depot(geste: "primeurs"))
        #expect(g(m).etat == nil && g(m).recus == 1 && g(m).manquent == 16 && g(m).montantManquant.centimes == 493_000 - mars.centimes)
        #expect(g(m).parMois[2] == enMars - 1)
        for i in 2...16 { m.recevoir(.papier(papier("p\(i)")), depot(geste: "primeurs")) }
        #expect(g(m).etat == nil && m.bilan!.pourcentage > avant)
        m.recevoir(.papier(papier("p17")), depot(geste: "primeurs"))
        #expect(g(m).etat == .recu)
    }

    // MARK: L'année, paiement par paiement

    private func geste(_ m: Manque, _ id: Geste.ID) throws -> Geste { try #require(m.bilan?.gestes.first { $0.id == id }) }
    /// La liste et les nombres disent toujours la même chose.
    private func tient(_ g: Geste) -> Bool {
        // « Continuer sans » les garde tous dans les comptes.
        let p = (g.paiements ?? []).filter { g.etat == .force ? !$0.estRecu : $0.manque }, dit = g.etat == .force ? g.montant : g.montantManquant
        return g.manquent == p.count && (g.enRoute ?? 0) == p.count { $0.enRoute } && g.parMois.reduce(0, +) == p.count && dit == p.compactMap(\.montant).reduce(.zero, +)
    }

    @Test func chaquePaiementDeLAnneeAvanceSeul() throws {
        var m = try Exemples.manque()
        let halles = try geste(m, "halles"), un = try #require(halles.paiements?.first), somme = try #require(un.montant), total = m.dus.flatMap(\.paiements).count
        #expect(total == 77 && m.bilan?.fournisseurs.map(\.paiements.count) == [12, 28, 17, 1, 12] && m.bilan!.gestes.filter { $0.paiements != nil }.allSatisfy(tient))
        // Le même fournisseur, dans le mois et dans l'année.
        #expect(m.dus.filter { $0.clef == "primeurs lacroix" }.map(\.paiements.count) == [3, 17])

        // Prise, puis arrivée.
        m.attendre("e", depot(paiement: un.id))
        var g = try geste(m, "halles")
        #expect(g.manquent == 28 && g.aTrouver == 27 && g.etat == nil && g.montant == halles.montant && tient(g))
        m.recevoir(.papier(papier("p")), depot(paiement: un.id))
        g = try geste(m, "halles")
        #expect(g.recus == 1 && g.manquent == 27 && g.montantManquant.centimes == halles.montant.centimes - somme.centimes && g.parMois[0] == 2 && tient(g))
        // Arrivée, elle l'emporte sur ce qu'il en dit.
        m.appliquer(dire(.explique(paiement: un.id, motif: .perdue)))
        #expect(try geste(m, "halles") == g)
    }

    @Test func ceQuIlNAPasSortDesComptes() throws {
        var m = try Exemples.manque()
        let avant = m, halles = try geste(m, "halles"), un = try #require(halles.paiements?.first), somme = try #require(un.montant)
        m.appliquer(dire(.explique(paiement: un.id, motif: .personnelle)))
        var g = try geste(m, "halles")
        #expect(g.nombre == 27 && g.manquent == 27 && g.recus == nil && g.montant.centimes == halles.montant.centimes - somme.centimes && tient(g))
        #expect(m.bilan!.pourcentage >= avant.bilan!.pourcentage)
        // Il continue sans les autres, puis se ravise : ce qu'il avait dit de la première reste dit.
        m.appliquer(dire(.geste(id: "halles", etat: .force)))
        g = try geste(m, "halles")
        #expect(g.etat == .force && g.nombre == 28 && g.montant == halles.montant && g.paiements!.allSatisfy(\.estExplique) && tient(g))
        m.appliquer(dire(.geste(id: "halles", etat: .reprend)))
        #expect(try geste(m, "halles").paiements!.filter(\.estExplique).map(\.id) == [un.id])
        m.appliquer(dire(.reprend(paiement: un.id)))
        #expect(m == avant)
    }

    /// Il continue sans, puis en retrouve une : elle seule revient.
    @Test func ilEnRetrouveUne() throws {
        var m = try Exemples.manque()
        let un = try #require(try geste(m, "primeurs").paiements?.last)
        m.appliquer(dire(.geste(id: "primeurs", etat: .force)))
        m.appliquer(dire(.reprend(paiement: un.id)))
        var g = try geste(m, "primeurs")
        #expect(g.etat == nil && g.nombre == 1 && g.montant == un.montant && g.parMois[10] == 1 && tient(g))
        m.recevoir(.papier(papier("p")), depot(paiement: un.id))
        g = try geste(m, "primeurs")
        #expect(g.etat == .recu && g.nombre == 1 && g.manquent == 0 && tient(g))
        // Une seule facture, et il ne l'a pas : c'est tout le geste qui est dit.
        m.appliquer(dire(.explique(paiement: "froid-an-01", motif: .perdue)))
        #expect(try geste(m, "froid").etat == .force)
        m.appliquer(dire(.geste(id: "froid", etat: .reprend)))
        #expect(try geste(m, "froid").etat == nil && geste(m, "froid").manquent == 1)
    }

    /// Il continuait sans, et finit par écrire : c'est comme s'il avait écrit tout de suite.
    @Test func ilEcritFinalement() throws {
        var m = try Exemples.manque(), direct = m
        m.appliquer(dire(.geste(id: "primeurs", etat: .force)))
        m.appliquer(dire(.geste(id: "primeurs", etat: .demande)))
        direct.appliquer(dire(.geste(id: "primeurs", etat: .demande)))
        let g = try geste(m, "primeurs")
        #expect(g.etat == .demande && g.manquent == 17 && tient(g))
        #expect(m == direct)
    }

    /// Un mail est parti pour toutes : une photo de plus ne l'efface pas, et la même facture ne compte qu'une fois.
    @Test func leMailEtLesPhotosVontEnsemble() throws {
        var m = try Exemples.manque()
        let liste = try #require(try geste(m, "primeurs").paiements)
        m.appliquer(dire(.geste(id: "primeurs", etat: .demande)))
        m.recevoir(.papier(papier("p")), depot(paiement: liste[3].id, geste: "primeurs"))
        var g = try geste(m, "primeurs")
        #expect(g.etat == .demande && g.recus == 1 && g.manquent == 16 && tient(g))
        for p in liste { m.attendre("e-" + p.id, depot(paiement: p.id)) }
        g = try geste(m, "primeurs")
        #expect(g.etat == .attend && g.aTrouver == 0 && g.manquent == 16 && tient(g))
        for p in liste { m.recevoir(.papier(papier(p.id)), depot(paiement: p.id)) }
        #expect(try geste(m, "primeurs").etat == .recu)
    }

    /// Le cabinet a déjà reçu douze factures, et donne la liste des seize autres.
    @Test func ceQuiEstArriveAvantGardeSaPlace() throws {
        var m: Manque = try Exemples.lire("contrat-v1/annee.json")
        let avant = try geste(m, "2026-halles-moreau"), un = try #require(avant.paiements?.first)
        #expect(avant.nombre == 28 && avant.recus == 12 && avant.manquent == 16 && tient(avant))
        m.recevoir(.papier(papier("p")), depot(paiement: un.id))
        var g = try geste(m, "2026-halles-moreau")
        #expect(g.recus == 13 && g.manquent == 15 && g.nombre == 28 && g.montant == avant.montant && g.etat == .lecture && tient(g))
        for p in try #require(g.paiements).dropFirst() { m.appliquer(dire(.explique(paiement: p.id, motif: .perdue))) }
        g = try geste(m, "2026-halles-moreau")
        #expect(g.etat == .recu && g.nombre == 13 && g.recus == 13 && tient(g))
    }

    /// Un relevé couvre les douze loyers. Le ticket de carte, lui, ne vaut pas facture.
    @Test func unSeulPapierSuffitParfois() throws {
        var m = try Exemples.manque()
        m.recevoir(.papier(papier("p1")), depot(geste: "loyer"))
        #expect(m.bilan?.gestes.first { $0.id == "loyer" }?.etat == .recu)
        m.recevoir(.papier(papier("p2")), depot(.ticketCarte, geste: "froid"))
        #expect(m.bilan?.gestes.first { $0.id == "froid" }?.etat == .force)
        m.recevoir(.papier(papier("p3")), depot(.ticketCarte, paiement: "froid-1"))
        #expect(m.mois?.expliques == 1)
    }

    @Test func leFichierDeLAnnee() throws {
        var m = try Exemples.manque()
        let lu: FichierLu = try Exemples.lire("contrat-v1/fichier.json")
        #expect(lu.nouvelles == 28)
        m.recevoir(.fichier(FichierLu(lues: 10, deja: [0, 1], montant: nil)), depot(geste: "halles", .annee))
        #expect(m.bilan?.gestes.first { $0.id == "halles" }?.manquent == 20)
        m.recevoir(.fichier(lu), depot(geste: "halles", .annee))
        #expect(m.bilan?.gestes.first { $0.id == "halles" }?.etat == .recu)
        let deux = FichierLu(lues: 10, deja: [0, 3], montant: Montant(euros: 5)) + FichierLu(lues: 4, deja: [1], montant: nil)
        #expect(deux == FichierLu(lues: 14, deja: [0, 3, 11], montant: Montant(euros: 5)))
    }

    /// Pris sans réseau : plus rien à faire, mais rien n'est encore reçu.
    @Test func ceQuiAttendNEstPasRecu() throws {
        var m = try Exemples.manque()
        let avant = m.bilan!.pourcentage
        m.attendre("e1", depot(paiement: "froid-1"))
        #expect(m.mois?.reste == 6 && m.mois?.recus == 29 && m.mois?.enRoute == 1)
        for id in ["primeurs-1", "primeurs-2", "primeurs-3", "four-1", "caisse-12", "releve-12"] { m.attendre("e-" + id, depot(paiement: id)) }
        m.mois?.question?.reponse = "Un achat"
        #expect(m.mois?.reste == 0 && m.mois?.fini == false)

        m.attendre("e2", depot(geste: "halles", .annee))
        m.attendre("e3", depot(geste: "loyer"))
        #expect(m.bilan!.pourcentage == avant && m.bilan!.demandes.map(\.id) == ["loyer", "halles"])
        for i in 1...3 { m.attendre("f\(i)", depot(geste: "primeurs")) }
        let g = m.bilan!.gestes.first { $0.id == "primeurs" }!
        #expect(g.etat == nil && g.aTrouver == 14 && g.manquent == 17)
        m.attendre("e4", depot(geste: "stock"))
        #expect(m.bilan!.gestes.first { $0.genre == .chiffres }?.etat == nil)
    }
}
