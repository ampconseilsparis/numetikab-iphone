import Foundation
import Testing
@testable import Noyau

/// L'application et le serveur relisent les mêmes fichiers.
struct ContratTests {
    /// Lire, récrire, relire : rien ne se perd en route.
    private func allerRetour<T: Codable & Hashable>(_ nom: String, _ type: T.Type) throws {
        let lu = try Exemples.lire(nom, type), relu = try Contrat.lire(type, Contrat.ecrire(lu))
        #expect(relu == lu)
    }

    @Test func chaqueReponseSeLit() throws {
        try allerRetour("contrat-v1/accueil.json", Accueil.self)
        try allerRetour("contrat-v1/manque.json", Manque.self)
        try allerRetour("contrat-v1/papiers.json", [Papier].self)
        try allerRetour("contrat-v1/depot.json", Papier.self)
        try allerRetour("contrat-v1/recherche.json", Recherche.self)
        try allerRetour("contrat-v1/fichier.json", FichierLu.self)
        try allerRetour("contrat-v1/documents.json", Documents.self)
        try allerRetour("contrat-v1/courrier.json", Courrier.self)
        try allerRetour("contrat-v1/conversation.json", Conversation.self)
        try allerRetour("contrat-v1/message.json", Message.self)
        try allerRetour("contrat-v1/reponses.json", [Reponse].self)
        try allerRetour("contrat-v1/partage.json", Depot.self)
        try allerRetour("contrat-v1/gestion.json", Gestion.self)
    }

    /// « Partager » ne dit pas ce que c'est : seulement le nom du fichier, et chez qui il va.
    @Test func unDocumentPartageSEcritPareil() throws {
        let depot = Depot(genre: .aTrier, lecture: Lecture(nature: .document), origine: .partage, societe: "pizza-soleil", nom: "Releve decembre.pdf")
        #expect(try Exemples.lire("contrat-v1/partage.json", Depot.self) == depot)
    }

    /// Un fichier ajouté aux exemples sans être relu ici passerait inaperçu.
    @Test func aucunFichierOublie() throws {
        let noms = try FileManager.default.contentsOfDirectory(atPath: Exemples.dossier.appending(path: "contrat-v1").path())
        // Les messages sont relus par AvisTests, la gestion par GestionTests.
        #expect(noms.filter { $0.hasSuffix(".json") }.count == 14)
    }

    @Test func lesEtatsVoyagent() throws {
        for etat in [EtatPaiement.recu(papier: "p1"), .explique(.sansFacture), .attend(envoi: "e1")] {
            let relu = try Contrat.lire(EtatPaiement.self, Contrat.ecrire(etat))
            #expect(relu == etat)
        }
        let iphone = AdresseIphone(jeton: "0a1b", essai: true)
        #expect(try Contrat.lire(AdresseIphone.self, Contrat.ecrire(iphone)) == iphone)
        for visage in [Visage.yeux(), .lire, .page, .mail, .content, .desole, .date(20), .calcul("612 €"), .calcul()] {
            let parole = Parole("Oui", visage)
            let relue = try Contrat.lire(Parole.self, Contrat.ecrire(parole))
            #expect(relue == parole)
        }
    }

    /// Le serveur peut apprendre un nouveau visage avant l'application.
    @Test func unVisageInconnuRegarde() throws {
        let parole = try Contrat.lire(Parole.self, Data(#"{"dit": "Oui", "visage": "danse"}"#.utf8))
        #expect(parole == Parole("Oui"))
    }
}
