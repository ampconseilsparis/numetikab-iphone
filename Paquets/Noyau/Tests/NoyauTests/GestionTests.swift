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

    /// Le cabinet la fait : tant qu'elle n'existe pas, personne ne la doit.
    @Test func uneFactureDemandee() throws {
        let f = FactureFaite(id: "neuve", client: Client(nom: "Studio Neuf", mail: "bonjour@exemple.fr"), objet: "Buffet", montant: Montant(euros: 330), taux: 100, avant: le)
        // Envoyée deux fois, parce que la réponse s'est perdue : elle ne compte qu'une fois.
        let a = try #require(apres(.facture(f), .facture(f), .relance(creance: "mairie")).argent)
        #expect(a.aEncaisser.count == 1 && a.aEncaisser.last?.relance == true)
        #expect(a.factures == [FactureDemandee(id: "neuve", client: "Studio Neuf", objet: "Buffet", montant: Montant(euros: 330), etat: .demandee, le: le)])
        #expect(a.clients.count { $0.nom == "Studio Neuf" } == 1)
    }

    @Test func lesAvances() throws {
        let a = try #require(g.argent)
        #expect(a.du == Montant(centimes: 4_600))
        #expect(a.indemnite(3 * 38) == Montant(centimes: 7_250))
        let v = Avance(id: "t", nom: "Trajets", sous: "", montant: a.indemnite(3 * 38), kilometres: 114)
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
        #expect(Paroles.lot(lot).texte.contains("sont déjà prêts"))
    }

    // MARK: Un vrai client

    private func net(_ texte: String) -> String { texte.replacing("\u{a0}", with: " ").replacing("\u{202f}", with: " ") }

    /// On ne connaît pas ses ventes : la courbe ne montre que ce qui part, et le robot ne promet rien.
    @Test func sansSesVentes() throws {
        let vrai: Gestion = try Exemples.lire("contrat-v1/argent.json"), a = try #require(vrai.argent), p = Prevision(a, aujourdhui: le)
        #expect(!p.avecVentes && p.soldes.last == 8_420 - 214 - 1_210 - 1_850 && p.auPlusBas.solde == p.solde(Prevision.jours))
        #expect(net(Paroles.idee(p).texte) == "Sans compter vos ventes, il resterait 5 146 €.")
        #expect(net(Paroles.idee(Prevision(a, aujourdhui: le, avec: Idee(.acheter))).texte) == "Sans compter vos ventes, il manquerait 4 654 €.")
        #expect(Textes.Argent.estimation(p).contains("sans compter vos ventes") && !Textes.Argent.estimation(p).contains("TVA"))
        let lot = try #require(vrai.lots.first)
        #expect(net(Paroles.lot(lot).texte) == "1 papier sur 3 est déjà prêt.")
    }

    @Test func deQuandDatentLesChiffres() throws {
        let dit = { (j: Int) in net(Textes.Argent.calcule(Jour(annee: 2027, mois: 1, jour: j)!, aujourdhui: le)) }
        #expect(dit(13) == "Aujourd’hui" && dit(12) == "Hier soir" && dit(8) == "Le 8 janvier au soir")
        #expect(net(Textes.Argent.promis(.zero)) == "Rien n’est encore promis")
    }

    /// Le client l'envoie lui-même : le mail dit ce qui est vrai ce jour-là.
    @Test func relancerUnClient() throws {
        let vrai: Gestion = try Exemples.lire("contrat-v1/argent.json"), creances = try #require(vrai.argent).aEncaisser
        let corps = creances.map { net(Textes.Argent.corpsRelance($0, aujourdhui: le, signature: "Nadia Ferrand, Pizza Soleil")) }
        #expect(corps[0].contains("« Buffet des vœux », de 640,00 €") && corps[0].contains("Elle était à payer avant le 8 janvier 2027.") && corps[0].hasSuffix("Pizza Soleil"))
        #expect(corps[2].contains("Elle est à payer avant le 4 février 2027."))
        // Trois factures chez le même client : un seul mail, qui les cite, et le total juste.
        #expect(corps[1].contains("Goûter de Noël, 410,00 €, à payer avant le 20 décembre 2026\nRepas du personnel, 350,00 €, à payer avant le 15 janvier 2027\nLes autres, 200,00 €"))
        #expect(corps[1].contains("Cela fait 960,00 € en tout.") && !corps[1].contains("«"))
    }

    /// On sait qu'il paie la TVA, pas encore combien : rien ne fait croire que tout est compté.
    @Test func quandLaTVAEstInconnue() throws {
        var a = try #require(g.argent)
        let avant = Prevision(a, aujourdhui: le)
        #expect(Paroles.idee(avant).texte == "Oui, vous pouvez." && !Paroles.aVous(a, le).texte.contains("TVA"))
        a.sansTva = true
        let p = Prevision(a, aujourdhui: le)
        #expect(!p.avecTVA && p.soldes == avant.soldes && Textes.Argent.estimation(p).contains("La TVA à payer"))
        #expect(net(Paroles.aVous(a, le).texte).hasSuffix("sont à vous, moins la TVA à payer.") && net(Paroles.idee(p).texte) == "Oui, si vous gardez de quoi payer la TVA.")
    }

    /// Son adresse, tapée une fois, ne se redemande plus.
    @Test func lAdresseSeRetient() throws {
        var vrai: Gestion = try Exemples.lire("contrat-v1/argent.json")
        let f = FactureFaite(id: "f", client: Client(nom: "École des Tilleuls", mail: "ecole@exemple.fr"), objet: "Goûter", montant: Montant(euros: 90), taux: 100, avant: le)
        vrai.appliquer(Reponse(societe: vrai.societe, quoi: .facture(f), le: Moment(jour: le, heure: 9, minute: 0)))
        #expect(vrai.argent?.clients.map(\.mail) == ["comptabilite@exemple.fr", "ecole@exemple.fr"])
    }
}
