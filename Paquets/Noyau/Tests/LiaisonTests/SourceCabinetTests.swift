import Foundation
import Noyau
import Testing
@testable import Liaison

/// Ce que l'application et le cabinet se disent, mot pour mot.
struct SourceCabinetTests {
    private let cabinet = CabinetDePoche()
    private let cles: ClesDEssai
    private let source: SourceCabinet

    init() {
        cles = ClesDEssai(cabinet)
        source = SourceCabinet(adresse: URL(string: "https://cabinet.exemple.fr")!, cles: cles, telephone: .init(nom: "iPhone", modele: "iPhone", version: "1.0")) { [cabinet] in try await cabinet.repondre($0) }
    }

    private func entrer() async throws { try await source.entrer("nadia@exemple.fr", code: "123456") }
    private func fois(_ route: String) async -> Int { await cabinet.routes.count { $0 == route } }

    private let facture = Depot(
        fichier: Data("%PDF un original".utf8), genre: .aTrier, lecture: Lecture(nature: .document), origine: .partage, societe: "pizza-soleil", nom: "Releve decembre.pdf"
    )

    // MARK: Entrer

    @Test func unCodePuisLesComptes() async throws {
        try await source.envoyerCode("nadia@exemple.fr")
        await #expect(throws: Refus.mauvaisCode(reste: 4)) { try await source.entrer("nadia@exemple.fr", code: "000000") }
        #expect(cles.appareil == nil)
        try await entrer()
        #expect(cles.appareil == "tel-1")
        let a = try await source.accueil(), m = try await source.manque()
        #expect(a.personne.prenom == "Nadia" && m.societe == "pizza-soleil")
        // La personne d'abord, le défi ensuite : il ne vaut qu'un instant. Et une seule session pour les deux lectures.
        let suite = await cabinet.routes.dropFirst(3)
        #expect(Array(suite) == ["le visage", "session/defi", "session/ouvrir", "accueil", "societes/pizza-soleil/manque"])
    }

    @Test func leCabinetDitPourquoiLeCodeNeVaPas() async {
        await cabinet.imposer("acces/confirmer", #"{"refus":"trop"}"#, 403)
        await #expect(throws: Refus.tropDEssais) { try await entrer() }
        await cabinet.imposer("acces/confirmer", #"{"refus":"perime"}"#, 403)
        await #expect(throws: Refus.codePerime) { try await entrer() }
        await cabinet.imposer("acces/confirmer", "", 502)
        await #expect(throws: Refus.horsLigne) { try await entrer() }
        cles.retirerLeCode()
        await #expect(throws: Refus.sansCode) { try await entrer() }
    }

    // MARK: Les sessions

    @Test func cinqDemandesNeDemandentQuUnVisage() async throws {
        try await entrer()
        _ = try await source.accueil()
        await cabinet.oublierLesSessions()
        async let m = source.manque(), p = source.papiers(), d = source.documents(), c = source.conversation(), g = source.accueil()
        _ = try await (m, p, d, c, g)
        #expect(await fois("le visage") == 2)
    }

    /// Fermé chez le cabinet : les clés restent, le temps que l'application puisse le dire.
    @Test func leCabinetFermeLAcces() async throws {
        try await entrer()
        await cabinet.fermer()
        await #expect(throws: AccesFerme()) { _ = try await source.accueil() }
        #expect(await fois("session/ouvrir") == 2)
        #expect(cles.appareil == "tel-1")
        await source.oublier()
        #expect(cles.appareil == nil)
    }

    // MARK: Envoyer

    /// Il part sans que personne se montre : c'est ce que fait « Partager », et ce que fait l'iPhone tout seul.
    @Test func unPapierPartSansVisage() async throws {
        try await entrer()
        let recu = try await source.deposer("empreinte-1", facture)
        #expect(recu.papier?.fournisseur == "Primeurs Lacroix")
        let d = try #require(await cabinet.recues.last)
        #expect(d.route == "societes/pizza-soleil/papiers" && d.session == .envoyer)
        #expect(d.morceaux["envoi"] == "empreinte-1" && d.morceaux["fichier"] == "%PDF un original")
        var fiche = try Contrat.lire(Depot.self, Data((d.morceaux["fiche"] ?? "").utf8))
        fiche.fichier = facture.fichier
        #expect(fiche == facture)
        #expect(await fois("le visage") == 0)
    }

    @Test(arguments: [
        (413, "trop_lourd", Envoi.Refus.tropLourd), (422, "illisible", .illisible), (422, "vide", .vide), (422, "trop_de_pages", .tropDePages),
        (404, "introuvable", .pasPris), (409, "pas_encore", .pasPris),
    ])
    func leCabinetNEnVeutPas(_ statut: Int, _ mot: String, _ refus: Envoi.Refus) async throws {
        try await entrer()
        await cabinet.imposer("societes/pizza-soleil/papiers", #"{"refus":"\#(mot)"}"#, statut)
        await #expect(throws: refus) { _ = try await source.deposer("empreinte-1", facture) }
    }

    /// Une panne n'est pas un refus : le papier attend, et repart plus tard.
    @Test func leCabinetEstEnPanne() async throws {
        try await entrer()
        await cabinet.imposer("societes/pizza-soleil/papiers", "", 503)
        await #expect(throws: SourceCabinet.Panne.serveur(503)) { _ = try await source.deposer("empreinte-1", facture) }
    }

    @Test func uneReponseQuIlNAttendPlus() async throws {
        try await entrer()
        await cabinet.imposer("societes/pizza-soleil/reponses", #"{"refus":"introuvable"}"#, 404)
        let r = Reponse(societe: "pizza-soleil", quoi: .reprend(paiement: "froid-1"), le: Moment(jour: Jour(annee: 2027, mois: 1, jour: 13)!, heure: 14, minute: 2))
        await #expect(throws: PasPris()) { try await source.repondre(r) }
    }

    // MARK: L'argent et les originaux

    @Test func lArgentVientDuCabinet() async throws {
        try await entrer()
        let g = try await source.gestion()
        #expect(g.argent?.banque == "Banque des Lilas" && g.equipe == nil && g.lots.count == 1 && g.signatures.count == 1)
        #expect(await cabinet.routes.last == "societes/pizza-soleil/gestion")
    }

    /// Un cabinet qui n'a pas encore cette partie ne sait que faire signer. Une panne, elle, reste une panne.
    @Test func unCabinetPasEncoreAJour() async throws {
        try await entrer()
        await cabinet.imposer("societes/pizza-soleil/gestion", #"{"refus":"introuvable"}"#, 404)
        await cabinet.imposer("societes/pizza-soleil/signatures", #"{"signatures":[{"id":"lettre","nom":"Lettre de mission","de":"Cabinet"}]}"#)
        let g = try await source.gestion()
        #expect(g.argent == nil && g.lots.isEmpty && g.signatures.map(\.id) == ["lettre"])
        await cabinet.imposer("societes/pizza-soleil/gestion", "", 503)
        await #expect(throws: SourceCabinet.Panne.serveur(503)) { _ = try await source.gestion() }
    }

    @Test func lOriginalTelQuel() async throws {
        try await entrer()
        await cabinet.imposer("documents/kbis/contenu", "%PDF le Kbis")
        await cabinet.imposer("papiers/p1/contenu", #"{"refus":"introuvable"}"#, 404)
        let kbis = try await source.original(.document("kbis"))
        #expect(kbis == Data("%PDF le Kbis".utf8))
        await #expect(throws: PasPris()) { _ = try await source.original(.papier("p1")) }
    }

    /// Un papier demandé va dans la conversation, avec son numéro : rejoué, il ne compte qu'une fois.
    @Test func unPapierDemande() async throws {
        try await entrer()
        let r = Reponse(societe: "pizza-soleil", quoi: .message(id: "m1", texte: "Un Kbis récent ?"), le: Moment(jour: Jour(annee: 2027, mois: 1, jour: 13)!, heure: 14, minute: 2))
        try await source.repondre(r)
        let d = try #require(await cabinet.recues.last), ecrit = String(decoding: d.corps, as: UTF8.self)
        #expect(d.route == "societes/pizza-soleil/messages" && ecrit.contains(#""id":"m1""#) && ecrit.contains("Un Kbis récent ?"))
        // Trop de questions aujourd'hui : elle ne bloque pas les réponses d'après.
        await cabinet.imposer("societes/pizza-soleil/messages", #"{"refus":"trop"}"#, 429)
        await #expect(throws: PasPris()) { try await source.repondre(r) }
    }

    /// On ne signe pas ce qu'on n'a pas lu.
    @Test func laPageOuSignerAttendLaLecture() async throws {
        try await entrer()
        await cabinet.imposer("signatures/lettre/signer", #"{"refus":"pas_lue"}"#, 409)
        await #expect(throws: SourceCabinet.Panne.pasLue) { _ = try await source.pageOuSigner("lettre") }
        await cabinet.imposer("signatures/lettre/signer", #"{"adresse":"https://signature.exemple.fr/page"}"#)
        let page = try await source.pageOuSigner("lettre")
        #expect(page?.absoluteString == "https://signature.exemple.fr/page")
    }

    @Test func lAdresseQueDonneApple() async throws {
        try await entrer()
        try await source.joindre(AdresseIphone(jeton: "ab12", essai: true))
        let d = try #require(await cabinet.recues.last), ecrit = String(decoding: d.corps, as: UTF8.self)
        #expect(d.route == "appareils/moi/adresse" && ecrit.contains(#""jeton":"ab12""#) && ecrit.contains(#""essai":true"#))
    }

    // MARK: Écouter

    /// Il ne parle que de ce qui change.
    @Test func leGuetNeRepeteRien() async throws {
        let rien = await source.guetter()
        #expect(rien.isEmpty)
        try await entrer()
        _ = try await source.accueil()
        _ = try await (source.manque(), source.papiers(), source.conversation())
        let calme = await source.guetter()
        #expect(calme.isEmpty)
        await cabinet.imposer("societes/pizza-soleil/papiers", "[]")
        let neuf = await source.guetter()
        #expect(neuf == [.papiers([], societe: "pizza-soleil")])
        await cabinet.oublierLesSessions()
        await cabinet.fermer()
        let fini = await source.guetter()
        #expect(fini == [.fermee])
    }
}
