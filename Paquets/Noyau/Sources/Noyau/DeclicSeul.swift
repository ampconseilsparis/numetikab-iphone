/// L'appareil prend la photo tout seul quand le papier ne bouge plus. Le même papier ne se prend pas deux fois.
public struct DeclicSeul: Hashable, Sendable {
    /// Le temps que l'anneau met à se remplir : assez pour bouger, si ce n'est pas le bon papier.
    public static let compte = 0.9
    /// Changer de papier, ou tourner la page, prend au moins ce temps. Une main qui tremble, non.
    public static let change = 0.6

    /// Faux tant que le papier déjà pris est encore devant lui.
    private var pret: Bool
    private var vide: Double?

    public init(premier: Bool) { pret = premier }

    /// Combien de papiers sont nets, et à quelle seconde. Vrai : le compte commence. Faux : il s'arrête.
    public mutating func voir(_ nets: Int, a seconde: Double) -> Bool {
        guard nets > 0 else {
            vide = vide ?? seconde
            return false
        }
        if let depuis = vide, seconde - depuis >= Self.change { pret = true }
        vide = nil
        return pret
    }
}

extension Lecture {
    /// La même page, prise deux fois : tout ce qui est écrit dessus est pareil. Deux factures d'un même fournisseur diffèrent au moins par leur date.
    public static func memePage(_ a: Lecture, _ dessus: [String], _ b: Lecture, _ autres: [String]) -> Bool {
        guard a == b else { return false }
        let l = lignes(dessus), m = lignes(autres)
        guard min(l.count, m.count) >= 4 else { return false }
        return Double(l.intersection(m).count) >= 0.9 * Double(max(l.count, m.count))
    }

    private static func lignes(_ l: [String]) -> Set<String> { Set(l.map(\.simplifie).filter { $0.count > 2 }) }
}
