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
        try allerRetour("contrat-v1/annee.json", Manque.self)
        try allerRetour("contrat-v1/argent.json", Gestion.self)
        try allerRetour("contrat-v1/fichier-recu.json", FichierLu.self)
        try allerRetour("contrat-v1/originaux.json", Documents.self)
    }

    /// Le mot du cabinet est facultatif, et ne se perd pas.
    @Test func leMotDuCabinet() throws {
        let lu = try Contrat.lire(Fournisseur.self, Data(#"{"id":"a","nom":"Kbis","nature":"document","ou":"","mot":"Il date de 2023.","paiements":[]}"#.utf8))
        #expect(try lu.mot == "Il date de 2023." && Contrat.lire(Fournisseur.self, Contrat.ecrire(lu)) == lu)
    }

    /// Une société pas encore lue le dit. Un cabinet qui ne sait pas encore le dire se lit comme avant.
    @Test func laListeSePrepare() throws {
        let neuve = try Contrat.lire(Manque.self, Data(#"{"societe": "a", "en_preparation": true}"#.utf8)), lue: Manque = try Exemples.lire("contrat-v1/manque.json")
        #expect(try neuve.enPreparation == true && neuve.mois == nil && Contrat.lire(Manque.self, Contrat.ecrire(neuve)) == neuve && lue.enPreparation == nil)
    }

    /// Ce que l'étape 4 ajoute, chez un vrai client.
    @Test func lesVraiesDonneesSeLisent() throws {
        let annee: Manque = try Exemples.lire("contrat-v1/annee.json"), b = try #require(annee.bilan)
        #expect(b.premierMois == 7 && b.puis == BilanEnCours.Puis(annee: 2027, nombre: 9))
        #expect(b.gestes.map(\.etat) == [.lecture, .demande, nil, nil] && b.gestes[1].mail == "factures@exemple.fr")
        let gestion: Gestion = try Exemples.lire("contrat-v1/argent.json"), a = try #require(gestion.argent)
        #expect(a.calculeLe == Jour(annee: 2027, mois: 1, jour: 12) && a.trajet == nil && a.rythme.isEmpty)
        #expect(a.aEncaisser.map(\.relance) == [true, nil, nil] && a.aEncaisser[1].factures?.count == 2 && a.clients.last?.mail == nil && a.sansTva == nil && a.taux == 100)
        #expect(a.factures?.map(\.etat) == [.demandee, .faite])
        #expect(gestion.lots.first?.pieces.map(\.etat) == [.prete, .aDemander, .photo] && gestion.signatures.first?.pages == 4)
        let documents: Documents = try Exemples.lire("contrat-v1/originaux.json"), recu: FichierLu = try Exemples.lire("contrat-v1/fichier-recu.json")
        #expect(documents.documents.count { $0.fichier == true } == 2 && recu.lues == 0 && recu.pages == 34)
    }

    /// Un cabinet qui n'a pas encore l'étape 4, et ce que l'iPhone gardait avant elle.
    @Test func lAncienneFormeSeLitEncore() throws {
        let ancien = try Exemples.bilan()
        #expect(ancien.premierMois == nil && ancien.puis == nil && ancien.dernierJour == Jour(annee: 2026, mois: 12, jour: 31))
        let lire = { (quoi: String) in try Contrat.lire(Reponse.Quoi.self, Data(quoi.utf8)) }
        let petits = try lire(#"{"sans_petits": {}}"#), chiffres = try lire(#"{"chiffres": {"stock": 500}}"#), geste = try lire(#"{"geste": {"id": "loyer", "etat": "demande"}}"#)
        #expect(petits == .sansPetits(annee: nil) && chiffres == .chiffres(annee: nil, stock: Montant(euros: 5), caisse: nil) && geste == .geste(id: "loyer", etat: .demande))
        let creance = try Contrat.lire(Creance.self, Data(#"{"id": "c", "client": "Studio", "objet": "Buffet", "montant": 100, "avant": "2027-02-08", "relance": true}"#.utf8))
        #expect(creance.relance == true && creance.mail == nil && creance.factures == nil)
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
        #expect(noms.filter { $0.hasSuffix(".json") }.count == 18)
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
