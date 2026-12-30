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
