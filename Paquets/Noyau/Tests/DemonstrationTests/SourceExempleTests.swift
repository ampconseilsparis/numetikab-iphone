import Foundation
import Testing
import Demonstration
import Noyau

/// La démonstration se comporte comme le serveur : on déroule tout le mois, sans écran.
struct SourceExempleTests {
    private static let dossier = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../Exemples").standardizedFileURL

    @Test func toutLeMoisSeRegle() async throws {
        let source = try SourceExemple(dossier: Self.dossier, lenteur: 0), scenario = try Scenario(dossier: Self.dossier)
        let manque = await source.manque()
        var mois = try #require(manque.mois)
        for p in scenario.papiers {
            // Chaque papier inventé retrouve son paiement tout seul.
            #expect(Rapprochement.chercher(p.lecture, dans: mois.fournisseurs) == .sur(p.paiement))
            let recu = await source.deposer(Depot(lecture: p.lecture, paiement: p.paiement))
            #expect(recu.etape == .rangee)
            mois.noter(.recu(papier: recu.id), pour: p.paiement)
            var dernier: Papier?
            for await suite in await source.suivre(recu.id) { dernier = suite }
            #expect(dernier?.etape == .rapprochee)
        }
        #expect(mois.reste == 0 && mois.recus == 36)
    }

    @Test func laRechercheDitOuElleEtait() async throws {
        let source = try SourceExemple(dossier: Self.dossier, lenteur: 0)
        #expect(await source.chercher("primeurs-1").trouve != nil)
        #expect(await source.chercher("releve-12").dit != nil)
        #expect(await source.chercher("verger-1") == Recherche())
    }

    @Test func lesQuestionsProposeesOntLeurReponse() async throws {
        let source = try SourceExemple(dossier: Self.dossier, lenteur: 0)
        for q in try await source.conversation().idees {
            let r = await source.demander(q)
            #expect(r.source != nil, "\(q)")
        }
        #expect(await source.demander("Quel temps fait-il ?").source == nil)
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
