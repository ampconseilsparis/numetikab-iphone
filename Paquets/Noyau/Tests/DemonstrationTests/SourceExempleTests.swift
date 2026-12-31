import Foundation
import Testing
import Demonstration
import Noyau

/// La démonstration se comporte comme le serveur : on déroule tout le mois, sans écran.
struct SourceExempleTests {
    private static let dossier = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../Exemples").standardizedFileURL

    /// Le mois, puis le reste de l'année : tout ce que le cabinet attend.
    @Test func toutSeRegle() async throws {
        let source = try SourceExemple(dossier: Self.dossier, lenteur: 0), scenario = try Scenario(dossier: Self.dossier)
        var manque = await source.manque()
        for p in scenario.papiers {
            // Chaque papier inventé retrouve son paiement tout seul.
            #expect(Rapprochement.chercher(p.lecture, dans: manque.dus) == .sur(p.paiement), "\(p.paiement)")
            let depot = Depot(lecture: p.lecture, paiement: p.paiement), recu = try await source.deposer(p.paiement, depot)
            let papier = try #require(recu.papier)
            #expect(papier.etape == .rangee)
            // La réponse s'est perdue, il repart : il ne compte qu'une fois.
            let encore = try await source.deposer(p.paiement, depot)
            #expect(encore == recu)
            // L'iPhone et le cabinet tiennent la même liste.
            manque.recevoir(recu, depot)
            let cabinet = await source.manque()
            #expect(cabinet == manque)
            var dernier: Papier?
            for await suite in await source.suivre(papier.id) { dernier = suite }
            #expect(dernier?.etape == .rapprochee)
        }
        #expect(manque.mois?.reste == 0 && manque.mois?.recus == 36)
        // De l'année, il ne reste que le stock et la caisse.
        #expect(manque.dus.allSatisfy(\.manquants.isEmpty) && manque.bilan?.aFaire.map(\.id) == ["stock"])
        let papiers = try await source.papiers()
        #expect(papiers.count { $0.etape == .rapprochee && $0.id.hasPrefix("envoi-") } == scenario.papiers.count)
    }

    /// Envoyé par « Partager » : personne n'a dit ce que c'était. Le cabinet le trouve, et la ligne qui l'attendait disparaît.
    @Test func leCabinetTrieCeQuiEstPartage() async throws {
        let source = try SourceExemple(dossier: Self.dossier, lenteur: 0)
        for (n, reste) in [(1, 6), (2, 6)] {
            let depot = Depot(genre: .aTrier, lecture: Lecture(nature: .document), origine: .partage, nom: "Releve decembre.pdf"), recu = try await source.deposer("p\(n)", depot)
            let arrive = try #require(recu.papier)
            #expect(arrive.nature == .document && arrive.etape == .recue && arrive.fournisseur == "Releve decembre")
            var suite: [Papier] = []
            for await p in await source.suivre(arrive.id) { suite.append(p) }
            #expect(suite.count { $0.id == arrive.id } == suite.count)
            if n == 1 {
                #expect(suite.map(\.nature) == [.releve, .releve, .releve] && suite.map(\.etape) == [.rangee, .saisie, .rapprochee])
            } else {
                // Le même relevé une deuxième fois, plus personne ne l'attend : la personne qui suit le dossier regarde.
                #expect(suite.map(\.nature) == [.document] && suite.last?.etat != nil)
            }
            let manque = await source.manque()
            #expect(manque.mois?.reste == reste)
        }
    }

    /// Ce que le client dit reste dit, même s'il ferme l'application et la rouvre.
    @Test func rienNeSOublie() async throws {
        let source = try SourceExemple(dossier: Self.dossier, lenteur: 0), le = try Scenario(dossier: Self.dossier).maintenant
        await source.repondre(Reponse(societe: nil, quoi: .rappel(quand: .dimanche), le: le))
        let accueil = try await source.accueil(), avant = try await source.conversation()
        #expect(accueil.rappel == .dimanche)
        let question = try #require(avant.idees.first)
        _ = await source.demander(question, id: "q")
        _ = try await source.deposer("c", Depot(genre: .courrier, lecture: Lecture(nature: .courrier)))
        let apres = try await source.conversation()
        #expect(apres.messages.count == avant.messages.count + 3 && !apres.idees.contains(question))
        #expect(apres.messages.last?.id == "c" && apres.messages.last?.courrier != nil)
        let lu = try await source.deposer("f", Depot(genre: .annee, lecture: Lecture(nature: .facture), origine: .fichier, geste: "halles"))
        #expect(lu.fichier?.nouvelles == 28)
        let fini = await source.manque()
        #expect(fini.bilan?.gestes.first { $0.id == "halles" }?.etat == .recu)
    }

    /// Un relevé en photo répond pour toute l'année. En fichier, il attend que l'agent l'ouvre.
    @Test(arguments: [(Papier.Origine.photo, 1), (.fichier, 0)]) func unSeulPapierPourLAnnee(_ origine: Papier.Origine, _ lues: Int) async throws {
        let source = try SourceExemple(dossier: Self.dossier, lenteur: 0)
        let lu = try await source.deposer("r", Depot(genre: .annee, lecture: Lecture(nature: .facture), origine: origine, geste: "loyer"))
        #expect(lu.fichier?.lues == lues)
        var loyer = await source.manque().bilan?.gestes.first { $0.id == "loyer" }
        while loyer?.etat != .recu, !Task.isCancelled {
            await Task.yield()
            loyer = await source.manque().bilan?.gestes.first { $0.id == "loyer" }
        }
        #expect(loyer?.paiements?.allSatisfy(\.estRecu) == true)
    }

    /// L'application se ferme juste après deux envois, puis se rouvre : le cabinet a continué, et il ne redemande rien.
    @Test func ilSeSouvientEntreDeuxOuvertures() async throws {
        let memoire = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).appending(path: "cabinet.json")
        defer { try? FileManager.default.removeItem(at: memoire.deletingLastPathComponent()) }
        func ouvrir() throws -> SourceExemple { try SourceExemple(dossier: Self.dossier, lenteur: 0, memoire: memoire) }
        let scenario = try Scenario(dossier: Self.dossier), papier = try #require(scenario.papiers.first), depot = Depot(lecture: papier.lecture, paiement: papier.paiement)
        let premiere = try ouvrir()
        _ = try await premiere.deposer("a", depot)
        _ = try await premiere.deposer("b", Depot(genre: .aTrier, lecture: Lecture(nature: .document), origine: .partage, nom: "Releve decembre.pdf"))
        await premiere.repondre(Reponse(societe: nil, quoi: .rappel(quand: .dimanche), le: scenario.maintenant))

        let deuxieme = try ouvrir()
        let manque = await deuxieme.manque(), accueil = try await deuxieme.accueil(), papiers = try await deuxieme.papiers()
        #expect(manque.mois?.reste == 5 && accueil.rappel == .dimanche)
        let venus = papiers.filter { $0.id.hasPrefix("envoi-") }
        #expect(venus.map(\.nature) == [.releve, papier.lecture.nature] && venus.map(\.etape) == [.rapprochee, .rapprochee])
        // Le même envoi repart parce que la réponse s'était perdue : il ne compte qu'une fois.
        _ = try await deuxieme.deposer("a", depot)
        let encore = await deuxieme.manque()
        #expect(encore == manque)

        // Son accès fermé partout, tout repart du premier jour.
        await deuxieme.fermerAcces(partout: true)
        let troisieme = try ouvrir(), neuf = try SourceExemple(dossier: Self.dossier, lenteur: 0)
        let vide = await troisieme.manque(), debut = await neuf.manque()
        #expect(vide == debut)
    }

    /// Un document que le cabinet attendait est reçu, et c'est tout : il n'a pas de paiement à retrouver.
    @Test func unDocumentDemandeEstRecu() async throws {
        let scenario = try Scenario(dossier: Self.dossier), demande = try #require(scenario.demandes.first), source = try SourceExemple(dossier: Self.dossier, lenteur: 0)
        let recu = try await source.deposer("a", Depot(lecture: Lecture(nature: .document, fournisseur: demande.nom), paiement: demande.paiements.first?.id))
        guard case .papier(let p) = recu else { throw PasPris() }
        #expect(p.fournisseur == "Assurance du véhicule" && p.etat == "Reçu" && p.etape == .recue && Textes.Envoi.estReconnu(p))
        var suite = 0
        for await _ in await source.suivre(p.id) { suite += 1 }
        #expect(suite == 0)
    }

    /// Ses papiers sont dessinés : ils n'ont pas d'original. Un papier demandé, lui, va dans la conversation, une seule fois.
    @Test func unPapierDemandeSansOriginal() async throws {
        let source = try SourceExemple(dossier: Self.dossier, lenteur: 0), le = try Scenario(dossier: Self.dossier).maintenant
        await #expect(throws: PasPris()) { _ = try await source.original(.document("kbis")) }
        let avant = try await source.conversation().messages.count
        for _ in 0..<2 { await source.repondre(Reponse(societe: nil, quoi: .message(id: "m", texte: "Un Kbis récent ?"), le: le)) }
        let apres = try await source.conversation().messages
        #expect(apres.count == avant + 2 && apres.contains { $0.auteur == .client && $0.texte == "Un Kbis récent ?" })
    }

    @Test func laRechercheDitOuElleEtait() async throws {
        let source = try SourceExemple(dossier: Self.dossier, lenteur: 0)
        #expect(await source.chercher("primeurs-1").trouve != nil)
        #expect(await source.chercher("releve-12").dit != nil)
        #expect(await source.chercher("caisse-12") == Recherche())
    }

    @Test func lesQuestionsProposeesOntLeurReponse() async throws {
        let source = try SourceExemple(dossier: Self.dossier, lenteur: 0)
        for q in try await source.conversation().idees {
            let r = try await reponse(a: q, source)
            #expect(r?.auteur == .cabinet && r?.source != nil, "\(q)")
        }
        for f in await source.manque().mois?.duMois ?? [] {
            let r = try await reponse(a: Textes.Questions.ouTrouver(f.nature, 12, chez: f.nature == .releve ? f.nom : nil), source)
            #expect(r?.source != nil, "\(f.nom)")
        }
        // Celle-là, il ne sait pas : la bulle attend la personne qui suit le dossier.
        let attend = try await reponse(a: "Quel temps fait-il ?", source)
        #expect(attend?.auteur == .robot && attend?.texte == "")
        // Il les a toutes vues.
        await source.lue("tout")
        let vues = try await source.conversation()
        #expect(vues.nonLus == nil)
    }

    /// Ce que le cabinet répond, une fois la réponse relue. La même question envoyée deux fois ne compte qu'une fois.
    private func reponse(a question: String, _ source: SourceExemple) async throws -> Message? {
        let avant = try await source.conversation().messages.count
        for _ in 0..<2 { _ = await source.demander(question, id: question) }
        let apres = try await source.conversation().messages
        #expect(apres.count == avant + 2)
        return apres.last
    }

    @Test func leCodeSeTrompeCinqFois() async throws {
        let source = try SourceExemple(dossier: Self.dossier, lenteur: 0)
        await source.envoyerCode("nadia@exemple.fr")
        for reste in [4, 3, 2, 1] {
            await #expect(throws: Refus.mauvaisCode(reste: reste)) { try await source.entrer("nadia@exemple.fr", code: "000000") }
        }
        await #expect(throws: Refus.tropDEssais) { try await source.entrer("nadia@exemple.fr", code: "000000") }
        await #expect(throws: Refus.tropDEssais) { try await source.entrer("nadia@exemple.fr", code: "123456") }
        await source.envoyerCode("nadia@exemple.fr")
        try await source.entrer("nadia@exemple.fr", code: "123456")
    }
}
