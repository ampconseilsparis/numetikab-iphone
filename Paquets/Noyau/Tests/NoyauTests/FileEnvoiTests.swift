import Foundation
import Testing
@testable import Noyau

struct FileEnvoiTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 0)
    private func envoi(_ id: String, octets: Int = 1_000, pages: Int = 1) -> Envoi { Envoi(empreinte: id, nom: "photo", octets: octets, pages: pages) }

    @Test func leMemeFichierNePartPasDeuxFois() {
        var f = FileEnvoi()
        #expect(f.ajouter(envoi("a")) == .accepte)
        #expect(f.ajouter(envoi("a")) == .dejaEnvoye)
        f.recu("a")
        #expect(f.ajouter(envoi("a")) == .dejaEnvoye)
        #expect(f.envois.count == 1)
    }

    @Test func onRefuseToutDeSuiteCeQuiNePasseraPas() {
        var f = FileEnvoi()
        #expect(f.ajouter(envoi("a", octets: 0)) == .refuse(.vide))
        #expect(f.ajouter(envoi("b", octets: 20_000_001)) == .refuse(.tropLourd))
        #expect(f.ajouter(envoi("c", pages: 41)) == .refuse(.tropDePages))
        #expect(f.ajouter(envoi("d", octets: 20_000_000, pages: 40)) == .accepte)
    }

    @Test func unParUnDansLOrdre() {
        var f = FileEnvoi()
        for id in ["a", "b"] { _ = f.ajouter(envoi(id)) }
        #expect(f.prochain(a: t0, reseau: false) == nil)
        #expect(f.prochain(a: t0, reseau: true)?.id == "a")
        f.avance("a", 0.4)
        #expect(f.prochain(a: t0, reseau: true) == nil)
        f.recu("a")
        #expect(f.prochain(a: t0, reseau: true)?.id == "b")
        #expect(f.enAttente == 1)
    }

    @Test func lesEssaisSEspacent() {
        var f = FileEnvoi()
        _ = f.ajouter(envoi("a"))
        var quand = t0
        for attente in [5.0, 15, 60, 300, 900, 900] {
            f.echoue("a", a: quand)
            #expect(f.prochain(a: quand.addingTimeInterval(attente - 1), reseau: true) == nil)
            quand = quand.addingTimeInterval(attente)
            #expect(f.prochain(a: quand, reseau: true)?.id == "a")
        }
        f.echoue("a", a: quand)
        f.reprendre()
        #expect(f.prochain(a: quand, reseau: true)?.id == "a")
    }

    /// L'application peut être fermée au milieu d'un envoi.
    @Test func rienNeSePerd() throws {
        var f = FileEnvoi()
        for id in ["a", "b"] { _ = f.ajouter(envoi(id)) }
        f.avance("a", 0.7)
        var relue = try JSONDecoder().decode(FileEnvoi.self, from: JSONEncoder().encode(f))
        #expect(relue == f)
        relue.rouvrir()
        #expect(relue.prochain(a: t0, reseau: true)?.id == "a" && relue.enAttente == 2)
    }

    @Test func unePhotoIllisibleSeReprend() {
        var f = FileEnvoi()
        _ = f.ajouter(envoi("a"))
        f.refuse("a", .illisible)
        #expect(f.enAttente == 0)
        #expect(f.ajouter(envoi("a")) == .refuse(.illisible))
        f.oublier("a")
        #expect(f.ajouter(envoi("a")) == .accepte)
    }
}
