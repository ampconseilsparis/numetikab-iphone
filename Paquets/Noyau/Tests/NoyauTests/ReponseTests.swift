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
        m.appliquer(dire(.explique(paiement: "verger-1", motif: .perdue)))
        #expect(m.mois?.reste == 6 && m.mois?.expliques == 1)
        m.appliquer(dire(.reprend(paiement: "verger-1")))
        #expect(m.mois?.reste == 7)
        m.appliquer(dire(.question(id: "virement-600", choix: "Un achat")))
        m.appliquer(dire(.question(id: "une-autre", choix: "Un salaire")))
        #expect(m.mois?.question?.reponse == "Un achat")
        m.appliquer(dire(.confie(proposition: "delmas", oui: true)))
        #expect(m.mois?.encoreAPrendre == 10)
    }

    /// Il a dit « je ne l'ai pas », et le papier est arrivé entre-temps.
    @Test func unPapierRecuLEmporte() throws {
        var m = try Exemples.manque()
        m.mois?.noter(.recu(papier: "p"), pour: "verger-1")
        m.bilan?.noter(.recu, pour: "loyer")
        for r in [Reponse.Quoi.explique(paiement: "verger-1", motif: .perdue), .reprend(paiement: "verger-1"), .geste(id: "loyer", etat: .demande)] { m.appliquer(dire(r)) }
        m.attendre("e", depot(paiement: "verger-1"))
        m.recevoir(.papier(papier("t")), depot(.ticketCarte, paiement: "verger-1"))
        #expect(m.mois?.fournisseurs.flatMap(\.paiements).first { $0.id == "verger-1" }?.etat == .recu(papier: "p"))
        #expect(m.bilan?.gestes.first { $0.id == "loyer" }?.etat == .recu)
    }

    @Test func lAnneeSuitSesReponses() throws {
        var m = try Exemples.manque()
        m.appliquer(dire(.geste(id: "loyer", etat: .demande)))
        #expect(m.bilan?.gestes.first?.etat == .demande && m.bilan?.gestes.first?.demandeLe == le)
        m.appliquer(dire(.sansPetits))
        #expect(m.bilan?.petits == nil)
        m.appliquer(dire(.chiffres(stock: Montant(euros: 2_340), caisse: nil)))
        #expect(m.bilan?.gestes.first { $0.genre == .chiffres }?.etat == .force)
        m.appliquer(dire(.chiffres(stock: Montant(euros: 2_340), caisse: Montant(euros: 312))))
        #expect(m.bilan?.gestes.first { $0.genre == .chiffres }?.etat == .recu)
    }

    @Test func unChiffreRepresParAbsenceVoyage() throws {
        for r in [Reponse.Quoi.chiffres(stock: nil, caisse: Montant(euros: 312)), .question(id: "q", choix: nil), .sansPetits] {
            let relue = try Contrat.lire(Reponse.self, Contrat.ecrire(dire(r)))
            #expect(relue == dire(r))
        }
    }

    /// Dix-sept factures : une photo n'en règle qu'une.
    @Test func ilLesFautToutes() throws {
        var m = try Exemples.manque()
        let g = { (m: Manque) in m.bilan!.gestes.first { $0.id == "primeurs" }! }, avant = m.bilan!.pourcentage
        let mars = g(m).parMois[2]
        m.recevoir(.papier(papier("p1")), depot(geste: "primeurs"))
        #expect(g(m).etat == nil && g(m).recus == 1 && g(m).manquent == 16 && g(m).montantManquant == Montant(centimes: 493_000 * 16 / 17))
        #expect(g(m).parMois[2] == max(0, mars - 1))
        for i in 2...16 { m.recevoir(.papier(papier("p\(i)")), depot(geste: "primeurs")) }
        #expect(g(m).etat == nil && m.bilan!.pourcentage > avant)
        m.recevoir(.papier(papier("p17")), depot(geste: "primeurs"))
        #expect(g(m).etat == .recu)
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
        for id in ["primeurs-1", "primeurs-2", "primeurs-3", "four-1", "verger-1", "releve-12"] { m.attendre("e-" + id, depot(paiement: id)) }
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
