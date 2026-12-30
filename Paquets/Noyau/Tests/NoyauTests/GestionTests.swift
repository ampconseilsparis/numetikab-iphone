import Foundation
@testable import Noyau
import Testing

/// L'argent, l'équipe, la signature : les calculs, et ce que chaque geste change.
struct GestionTests {
    let g: Gestion
    let le: Jour

    init() throws {
        g = try Contrat.lire(Gestion.self, Data(contentsOf: Exemples.dossier.appending(path: "contrat-v1/gestion.json")))
        le = try #require(Jour(annee: 2027, mois: 1, jour: 13))
    }

    private func apres(_ quoi: Reponse.Quoi...) -> Gestion {
        var g = g
        for q in quoi { g.appliquer(Reponse(societe: g.societe, quoi: q, le: Moment(jour: le, heure: 14, minute: 2))) }
        return g
    }

    @Test func ceQuiEstPromis() throws {
        let a = try #require(g.argent)
        #expect(a.promis(le) == Montant(euros: 11_020))
        #expect(a.aVous(le) == Montant(euros: 7_440))
        let r = Rampe(a, aujourdhui: le)
        #expect(r.diodes.count { $0 == .promise } == 21 && r.diodes.count == 36 && r.sujet == .argent)
    }

    @Test func leCalculDeLaTVATombeJuste() throws {
        for e in try #require(g.argent).aPayer {
            guard let c = e.calcul else { continue }
            #expect(c.map(\.montant).reduce(.zero, +) == e.montant)
        }
    }

    /// Les mêmes chiffres, calculés à part.
    @Test func laCourbe() throws {
        let a = try #require(g.argent), p = Prevision(a, aujourdhui: le)
        #expect(p.soldes.count == 93 && p.solde(0) == a.solde)
        #expect(p.auPlusBas.solde == Montant(centimes: 758_070))
        #expect(p.jour(p.auPlusBas.rang) == Jour(annee: 2027, mois: 3, jour: 1))
    }

    @Test func etSi() throws {
        let a = try #require(g.argent), bas = { (i: Idee) in Prevision(a, aujourdhui: le, avec: i).auPlusBas.solde.rond }
        #expect(bas(Idee(.acheter)) == Montant(euros: -2219).rond)
        #expect(bas(Idee(.acheter, pret: true)) == Montant(euros: 7359).rond)
        #expect(bas(Idee(.verser)) == Montant(euros: 5406).rond)
        #expect(Idee.cout(net: 1600) == 2290)
        #expect(Paroles.idee(Prevision(a, aujourdhui: le, avec: Idee(.acheter))).texte.contains("Il manquerait"))
        #expect(Paroles.idee(Prevision(a, aujourdhui: le)).visage == .content)
    }

    @Test(arguments: [55, 100, 200]) func laTVAFaitToujoursLeCompte(taux: Int) {
        for centimes in [1, 999, 33_000, 64_001] {
            let f = FactureFaite(id: "f", client: Client(nom: "Studio", mail: "bonjour@exemple.fr"), objet: "Buffet", montant: Montant(centimes: centimes), taux: taux, avant: le)
            #expect(f.horsTaxe + f.tva == f.montant)
        }
        let f = FactureFaite(id: "f", client: Client(nom: "Studio", mail: "bonjour@exemple.fr"), objet: "Buffet", montant: Montant(euros: 330), taux: 100, avant: le)
        #expect(f.horsTaxe == Montant(euros: 300))
    }

    @Test func uneFactureEstAEncaisser() throws {
        let f = FactureFaite(id: "neuve", client: Client(nom: "Studio Neuf", mail: "bonjour@exemple.fr"), objet: "Buffet", montant: Montant(euros: 330), taux: 100, avant: le)
        // Envoyée deux fois, parce que la réponse s'est perdue : elle ne compte qu'une fois.
        let a = try #require(apres(.facture(f), .facture(f), .relance(creance: "neuve")).argent)
        #expect(a.aEncaisser.count == 2 && a.aEncaisser.last?.relance == true)
        #expect(a.clients.count { $0.nom == "Studio Neuf" } == 1)
    }

    @Test func lesAvances() throws {
        let a = try #require(g.argent)
        #expect(a.du == Montant(centimes: 4_600))
        #expect(a.trajets(3) == Montant(centimes: 7_250))
        let v = Avance(id: "t", nom: "Trajets", sous: "", montant: a.trajets(3), kilometres: 114)
        #expect(try #require(apres(.avance(v)).argent).du == Montant(centimes: 11_850))
        #expect(try #require(apres(.avance(v), .rembourse(avances: a.avances.map(\.id) + ["t"])).argent).du == .zero)
    }

    @Test func lesHeuresEtLesAbsences() throws {
        let conge = Absence(genre: .conge, du: le.plus(7), au: le)
        // Les deux jours se remettent dans l'ordre, et le dimanche ne compte pas : du mercredi 13 au mercredi 20.
        #expect(conge.du == le && conge.ouvrables == 7)
        let envoyees = apres(.heures(salarie: "karim", ecart: 4), .envoieHeures)
        #expect(envoyees.equipe?.envoyees != nil && envoyees.equipe?.salaries.first?.ecart == 4)
        // Une correction après l'envoi : elles sont à renvoyer.
        let corrigees = apres(.envoieHeures, .absence(salarie: "lina", conge))
        #expect(corrigees.equipe?.envoyees == nil)
        #expect(apres(.absence(salarie: "lina", conge), .sansAbsence(salarie: "lina", conge)).equipe == g.equipe)
    }

    @Test func signerUneSeuleFois() throws {
        let s = try #require(apres(.signe(document: "lettre-2027", trace: Data([1]), pages: 4)).signatures.first)
        #expect(s.signeLe?.heure == 14)
    }

    @Test func toutesLesReponsesVoyagent() throws {
        let f = FactureFaite(id: "f", client: Client(nom: "Studio", mail: "bonjour@exemple.fr"), objet: "Buffet", montant: Montant(euros: 330), taux: 55, avant: le)
        let e = Embauche(id: "e", nom: "Sam", poste: "Cuisine", contrat: .cdd, debut: Moment(jour: le, heure: 10, minute: 0), net: Montant(euros: 1600))
        for q in [Reponse.Quoi.facture(f), .embauche(e), .doublon(id: "telecom", suite: .reclame), .absence(salarie: "lina", Absence(genre: .arret, du: le, au: le)), .signe(document: "l", trace: Data([1, 2]), pages: 4)] {
            let r = Reponse(societe: g.societe, quoi: q, le: Moment(jour: le, heure: 9, minute: 0))
            #expect(try Contrat.lire(Reponse.self, Contrat.ecrire(r)) == r)
        }
    }

    @Test func lesPhrases() throws {
        #expect(Textes.Equipe.heures(15167).contains("151,67") && Textes.Equipe.heures(10400).hasPrefix("104"))
        #expect(Textes.Argent.taux(55).hasPrefix("5,5") && Textes.Argent.taux(200).hasPrefix("20"))
        let lot = try #require(g.lots.first)
        #expect(lot.pretes == 6 && lot.pieces.count == 8)
    }
}
