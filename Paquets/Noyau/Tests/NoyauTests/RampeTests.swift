import Testing
@testable import Noyau

struct RampeTests {
    private func compter(_ d: [Rampe.Diode]) -> [Int] { [Rampe.Diode.pleine, .neuve, .expliquee, .vide].map { x in d.count { $0 == x } } }

    @Test func uneDiodeParPapier() throws {
        let m = try Exemples.mois()
        #expect(compter(Rampe(m).diodes) == [29, 0, 0, 7])
        #expect(compter(Rampe(m, neufs: 4).diodes) == [25, 4, 0, 7])
        // Pris sans réseau : la diode ne s'allume que quand le papier est arrivé.
        var attend = m
        attend.noter(.attend(envoi: "e1"), pour: "froid-1")
        #expect(compter(Rampe(attend).diodes) == [29, 0, 0, 7])
    }

    @Test func leMoisProchain() throws {
        var m = try Exemples.mois()
        #expect(m.aPrendre == 14 && m.encoreAPrendre == 14)
        m.propositions[0].acceptee = true
        m.propositions[1].acceptee = true
        #expect(m.encoreAPrendre == 7)
        let r = Rampe(promesse: m, mois: 2)
        #expect(compter(r.diodes) == [22, 7, 0, 7])
        #expect(r.legende.replacing("\u{a0}", with: " ").simplifie == "en fevrier, 29 papiers sur 36 viendront sans vous")
    }

    @Test func unGrosMoisTientSurLaRampe() {
        #expect(compter(Rampe.ranger(pleins: 180, neufs: 1, expliques: 10, sur: 200)) == [35, 1, 2, 2])
        // Il manque un papier sur deux cents : une diode reste vide.
        #expect(compter(Rampe.ranger(pleins: 199, neufs: 0, expliques: 0, sur: 200)) == [39, 0, 0, 1])
        #expect(compter(Rampe.ranger(pleins: 190, neufs: 0, expliques: 10, sur: 200)) == [38, 0, 2, 0])
        #expect(Rampe.ranger(pleins: 0, neufs: 0, expliques: 0, sur: 0).isEmpty)
    }
}
