import Foundation
import Testing
@testable import Noyau

/// L'application se ferme au milieu d'un envoi, le téléphone s'éteint : tout est encore là.
struct ReserveTests {
    /// Un dossier avec une espace, comme sur l'iPhone.
    private func reserve() -> Reserve { Reserve(dossier: FileManager.default.temporaryDirectory.appending(path: "En attente \(UUID().uuidString)")) }
    private func envoi(_ id: String) -> Envoi { Envoi(empreinte: id, nom: "photo", octets: 3) }
    private func depot(_ texte: String, _ paiement: String? = nil) -> Depot {
        Depot(fichier: Data(texte.utf8), lecture: Lecture(nature: .facture, fournisseur: "Froid Express", montant: Montant(centimes: 28_417)), origine: .fichier, societe: "pizza-soleil", paiement: paiement)
    }

    @Test func lesPapiersReviennentDansLOrdre() throws {
        let r = reserve(), t0 = Date(timeIntervalSinceReferenceDate: 0)
        defer { r.vider() }
        #expect(r.papiers().isEmpty)
        try r.garder(envoi("b"), depot("deux", "froid-1"), le: t0.addingTimeInterval(60))
        try r.garder(envoi("a"), depot("un"), le: t0.addingTimeInterval(120))
        #expect(r.papiers().map(\.envoi.id) == ["b", "a"])
        #expect(r.papiers().first?.depot == depot("deux", "froid-1"))
        #expect(r.papiers(sauf: ["b"]).map(\.envoi.id) == ["a"])
        r.oublier("b")
        #expect(r.papiers().map(\.envoi.id) == ["a"])
    }

    @Test func lesReponsesAussi() throws {
        let r = reserve(), le = Moment(jour: Jour(annee: 2027, mois: 1, jour: 13)!, heure: 14, minute: 2)
        defer { r.vider() }
        let dites = [Reponse(societe: nil, quoi: .chiffres(annee: 2026, stock: Montant(euros: 5), caisse: nil), le: le), Reponse(societe: "s", quoi: .message(id: "m", texte: "Un Kbis ?"), le: le)]
        try r.garder(dites)
        #expect(r.reponses() == dites && r.papiers().isEmpty)
        try r.garder([])
        #expect(r.reponses().isEmpty)
    }

    /// On ne lui demande qu'une fois quand lui rappeler ses papiers.
    @Test func leRappelSeProposeUneFois() {
        let r = reserve()
        #expect(!r.rappelPropose)
        r.proposerRappel()
        #expect(r.rappelPropose && r.papiers().isEmpty)
        r.vider()
        #expect(!r.rappelPropose)
    }

    /// « Partager » sait chez qui va un papier, même sans réseau.
    @Test func laSocieteOuverteSeRetient() {
        let r = reserve(), soleil = Reserve.Ici(societe: "pizza-soleil", nom: "Pizza Soleil"), lune = Reserve.Ici(societe: "snack-lune", nom: "Snack Lune")
        #expect(r.ici == nil)
        r.retenir(soleil)
        #expect(r.ici == soleil && r.papiers().isEmpty)
        r.retenir(lune)
        #expect(r.ici == lune)
        r.vider()
        #expect(r.ici == nil)
    }

    @Test func fermerSonAccesNeLaisseRien() throws {
        let r = reserve()
        try r.garder(envoi("a"), depot("un"))
        r.vider()
        #expect(r.papiers().isEmpty)
        // Et l'application peut resservir.
        try r.garder(envoi("a"), depot("un"))
        #expect(r.papiers().count == 1)
        r.vider()
    }

    /// Deux pages prises, puis l'application se ferme : elles sont encore là. Une autre pile ne les touche pas.
    @Test func lesPhotosPasEncoreEnvoyees() throws {
        let r = reserve(), facture = UUID(), rafale = UUID()
        defer { r.vider() }
        #expect(r.piles([String].self).isEmpty)
        for page in ["1", "2"] {
            try r.poser(Data(page.utf8), page, dans: facture)
            try r.noter(page == "1" ? ["1"] : ["1", "2"], dans: facture)
        }
        try r.poser(Data("ticket".utf8), "1", dans: rafale)
        try r.noter(["1"], dans: rafale)
        #expect(Set(r.piles([String].self).map(\.contenu)) == [["1", "2"], ["1"]])
        #expect(r.photo("1", dans: facture) == Data("1".utf8) && r.photo("1", dans: rafale) == Data("ticket".utf8))

        r.lever(rafale)
        #expect(r.piles([String].self).map(\.id) == [facture] && r.photo("1", dans: rafale) == nil)
        // Elles ne se mélangent pas à ce qui attend de partir.
        #expect(r.papiers().isEmpty)
    }

    @Test func uneFicheAbimeeNEmpecheRien() throws {
        let dossier = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString), r = Reserve(dossier: dossier)
        defer { r.vider() }
        try r.garder(envoi("a"), depot("un"))
        try Data("abc".utf8).write(to: dossier.appending(path: "b.fiche"))
        #expect(r.papiers().map(\.envoi.id) == ["a"])
    }
}
