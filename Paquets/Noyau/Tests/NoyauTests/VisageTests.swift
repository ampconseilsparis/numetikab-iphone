import Foundation
import Testing
@testable import Noyau

struct VisageTests {
    /// `Visages.txt` : les diodes calculées par la maquette, un dessin de 21 lignes par visage.
    private static let maquette: [String: [String]] = {
        let fichier = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Visages.txt")
        let lignes = (try? String(contentsOf: fichier, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? []
        return Dictionary(uniqueKeysWithValues: stride(from: 0, to: lignes.count, by: 22).map { (lignes[$0], Array(lignes[$0 + 1..<$0 + 22])) })
    }()

    private func dessin(_ d: [Diode]) -> [String] {
        let vues = Set(d)
        return (0..<Visage.rangs).map { y in String((0..<Visage.colonnes).map { vues.contains(Diode(x: $0, y: y)) ? "#" : "." }) }
    }

    @Test(arguments: [
        ("yeux", Visage.yeux(), 2.6), ("yeuxPapier", .yeux(.papier), 2.6), ("lire0", .lire, 0), ("lire900", .lire, 0.9), ("lire2600", .lire, 2.6),
        ("somme", .calcul("214,60 €"), 0), ("somme2", .calcul("14 236 €"), 0), ("defile", .calcul(), 0.99),
        ("page1000", .page, 1), ("page2600", .page, 2.6), ("mail900", .mail, 0.9), ("mail2600", .mail, 2.6),
        ("date20", .date(20), 0), ("date4", .date(4), 0), ("content", .content, 0), ("desole", .desole, 0),
    ])
    func lesMemesDiodesQueLaMaquette(_ nom: String, _ visage: Visage, _ temps: Double) throws {
        // Une seconde tombe parfois juste sous le tic : on se place un cheveu après.
        let attendu = try #require(Self.maquette[nom])
        #expect(dessin(visage.diodes(temps: temps + 0.000_1)) == attendu)
    }

    @Test func ilCligneEtSuitDuRegard() throws {
        let yeux = try #require(Self.maquette["yeuxClin"]), desole = try #require(Self.maquette["desoleClin"])
        #expect(dessin(Visage.yeux().diodes(temps: 0, regard: Regard(2, -1), cligne: true)) == yeux)
        #expect(dessin(Visage.desole.diodes(temps: 0, cligne: true)) == desole)
    }

    @Test func uneSommeTientToujours() {
        for c in [0, 505, 21_460, 124_000, 1_423_600, 12_240_000, 99_999_999, 123_456_789_00] {
            guard case .calcul(let texte?) = Visage.somme(Montant(centimes: c)) else { Issue.record("pas une somme"); continue }
            #expect(Pinceau.largeur(texte) <= Visage.colonnes, "\(texte)")
        }
        #expect(Visage.somme(Montant(centimes: 21_460)) == .calcul(Montant(centimes: 21_460).complet))
    }

    @Test func seulsLesVisagesDuTravailBougent() {
        let bougent = [Visage.lire, .page, .mail, .calcul()].filter(\.bouge), fixes = [Visage.yeux(), .content, .desole, .date(4), .calcul("12 €")].filter(\.bouge)
        #expect(bougent.count == 4 && fixes.isEmpty)
    }
}
