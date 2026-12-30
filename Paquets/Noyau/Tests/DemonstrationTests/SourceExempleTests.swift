import Foundation
import Testing
import Demonstration
import Noyau

/// La démonstration se comporte comme le serveur : on déroule tout le mois, sans écran.
struct SourceExempleTests {
    private static let dossier = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../Exemples").standardizedFileURL

    @Test func toutLeMoisSeRegle() async throws {
        let source = try SourceExemple(dossier: Self.dossier, lenteur: 0), scenario = try Scenario(dossier: Self.dossier)
        var manque = await source.manque()
        for p in scenario.papiers {
            // Chaque papier inventé retrouve son paiement tout seul.
            #expect(Rapprochement.chercher(p.lecture, dans: manque.mois?.fournisseurs ?? []) == .sur(p.paiement))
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
        _ = await source.demander(question)
        _ = try await source.deposer("c", Depot(genre: .courrier, lecture: Lecture(nature: .courrier)))
        let apres = try await source.conversation()
        #expect(apres.messages.count == avant.messages.count + 3 && !apres.idees.contains(question))
        #expect(apres.messages.last?.id == "c" && apres.messages.last?.courrier != nil)
        let lu = try await source.deposer("f", Depot(genre: .annee, lecture: Lecture(nature: .facture), geste: "halles"))
        #expect(lu.fichier?.nouvelles == 28)
        let fini = await source.manque()
        #expect(fini.bilan?.gestes.first { $0.id == "halles" }?.etat == .recu)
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
            let r = await source.demander(q)
            #expect(r.source != nil, "\(q)")
        }
        #expect(await source.demander("Quel temps fait-il ?").source == nil)
        for f in await source.manque().mois?.duMois ?? [] {
            let r = await source.demander(Textes.Questions.ouTrouver(f.nature, 12, chez: f.nature == .releve ? f.nom : nil))
            #expect(r.source != nil, "\(f.nom)")
        }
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
