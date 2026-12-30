import Testing
@testable import Noyau

struct ParolesTests {
    private func net(_ p: Parole) -> String { p.texte.replacing("\u{a0}", with: " ") }

    @Test func leMoisSeResumeEnUnePhrase() throws {
        var m = try Exemples.mois()
        #expect(net(Paroles.mois(m, prenom: "Nadia")) == "Il me manque 7 papiers pour décembre.")
        for id in ["primeurs-1", "primeurs-2", "primeurs-3", "froid-1", "four-1", "releve-12"] { m.noter(.recu(papier: id), pour: id) }
        #expect(net(Paroles.mois(m, prenom: "Nadia")) == "Plus qu’un papier pour décembre !")
        m.noter(.explique(.sansFacture), pour: "verger-1")
        #expect(net(Paroles.mois(m, prenom: "Nadia")) == "Plus qu’une question pour décembre.")
        m.question?.reponse = "Un achat"
        #expect(net(Paroles.mois(m, prenom: "Nadia")) == "Tout y est. Merci Nadia !")
    }

    @Test func unFournisseurAuBonGenre() throws {
        let m = try Exemples.mois(), dit = { (id: String) in net(Paroles.fournisseur(m.fournisseurs.first { $0.id == id }!)) }
        #expect(dit("primeurs") == "Il en manque 3 chez Primeurs Lacroix.")
        #expect(dit("banque") == "Il me manque votre relevé.")
        #expect(dit("froid") == "Il n’en manque qu’une.")
        #expect(dit("verger") == "Il n’en manque qu’un.")
    }

    @Test func lAnneeGesteParGeste() throws {
        var b = try Exemples.bilan()
        let dit = { (b: BilanEnCours) in net(Paroles.bilan(b, collaborateur: "Claire")) }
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
        #expect(net(Paroles.viseur(.vise, nature: .facture, combien: 1)) == "Posez-la bien à plat.")
        #expect(net(Paroles.viseur(.vise, nature: .ticket, combien: 1)) == "Posez-le bien à plat.")
        #expect(net(Paroles.viseur(.net, nature: .facture, combien: 4)) == "J’en vois 4, allez-y !")
    }

    @Test func lesLignesDeLaListe() throws {
        let m = try Exemples.mois(), sous = { (id: String) in Textes.Factures.resume(m.fournisseurs.first { $0.id == id }!, mois: m.mois).replacing("\u{a0}", with: " ") }
        #expect(sous("banque") == "Relevé de décembre")
        #expect(sous("primeurs") == "3 factures")
        #expect(sous("froid") == "Facture du 12 décembre")
        #expect(sous("verger") == "Ticket du 19 décembre")
    }

    @Test func lesEspacesNeSeCoupentPas() {
        #expect(t("Bonjour ! 45 € à 6 h 05, 12 %.") == "Bonjour\u{a0}! 45\u{a0}€ à 6\u{a0}h\u{a0}05, 12\u{a0}%.")
        #expect(t("« Oui » ; non : si") == "«\u{a0}Oui\u{a0}»\u{a0}; non\u{a0}: si")
        #expect(t("28 heures et 6 hommes") == "28\u{a0}heures et 6\u{a0}hommes")
        #expect(t("J’en vois 4, allez-y !") == "J’en vois\u{a0}4, allez-y\u{a0}!")
        #expect(t("Il y en a 3 ou 12,5.") == "Il y en a 3\u{a0}ou\u{a0}12,5.")
        #expect(Typo.afficher("Allez-y, 1 312 € ?") == "Allez-\u{2060}y, 1\u{a0}312\u{a0}€\u{a0}?")
    }

    @Test func leMoisSeDitAvecSonArticle() {
        #expect(Textes.Factures.de(12) == "de décembre")
        #expect(Textes.Factures.de(4) == "d’avril")
        #expect(Textes.Factures.de(8) == "d’août")
        #expect(Textes.Factures.de(10) == "d’octobre")
    }
}
