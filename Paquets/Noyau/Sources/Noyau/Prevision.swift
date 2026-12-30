import Foundation

/// Le compte de la société, jour après jour, pendant trois mois : ce qui est prévu, et des ventes habituelles.
public struct Prevision: Hashable, Sendable {
    public static let jours = 92

    public let aujourdhui: Jour
    /// Un solde par jour, en euros, à partir d'aujourd'hui.
    public let soldes: [Double]
    /// Faux quand on ne connaît pas ses ventes habituelles : la courbe ne montre que ce qui part.
    public let avecVentes: Bool
    /// Faux quand la TVA à payer n'est pas connue : elle n'est pas dans la courbe.
    public let avecTVA: Bool

    public init(_ a: Argent, aujourdhui: Jour, avec idee: Idee? = nil) {
        self.aujourdhui = aujourdhui
        avecVentes = !a.rythme.isEmpty && a.semaine.count == 7
        avecTVA = a.sansTva != true
        var sorties = Array(repeating: 0.0, count: Self.jours + 1)
        for e in a.aPayer + a.ensuite {
            let d = e.jour.depuis(aujourdhui)
            if sorties.indices.contains(d) { sorties[d] += Double(e.montant.centimes) / 100 }
        }
        for (d, m) in idee?.sorties ?? [] where sorties.indices.contains(d) { sorties[d] += m }
        var solde = Double(a.solde.centimes) / 100, tous: [Double] = []
        for d in 0...Self.jours {
            // Le jour même est déjà dans le solde.
            if d > 0, avecVentes {
                let force = (a.rythme.first { d < $0.jours } ?? a.rythme.last)?.euros ?? 0
                solde += a.semaine[aujourdhui.plus(d).jourDeSemaine % 7] * force
            }
            solde -= sorties[d]
            tous.append(solde)
        }
        soldes = tous
    }

    /// Le jour le plus bas, et combien il restera.
    public var auPlusBas: (rang: Int, solde: Montant) {
        let bas = soldes.min() ?? 0
        return (soldes.firstIndex(of: bas) ?? 0, Self.montant(bas))
    }
    public func solde(_ rang: Int) -> Montant { Self.montant(soldes[max(0, min(Self.jours, rang))]) }
    public func jour(_ rang: Int) -> Jour { aujourdhui.plus(rang) }

    private static func montant(_ euros: Double) -> Montant { Montant(centimes: Int((euros * 100).rounded())) }
}

/// « Et si… » : ce que la personne envisage, et ce que ça ferait à son compte.
public struct Idee: Hashable, Sendable {
    public enum Genre: String, Hashable, Sendable, CaseIterable { case verser, acheter, embaucher }

    public var genre: Genre
    public var euros: Int
    /// Un achat payé sur quatre ans, au lieu d'une seule fois.
    public var pret = false

    public init(_ genre: Genre, euros: Int? = nil, pret: Bool = false) {
        self.genre = genre
        self.euros = euros ?? Self.depart(genre)
        self.pret = pret
    }

    private static func depart(_ g: Genre) -> Int {
        switch g {
        case .verser: 1500
        case .acheter: 9800
        case .embaucher: 1600
        }
    }

    public var bornes: ClosedRange<Double> {
        switch genre {
        case .verser: 500...6000
        case .acheter: 1000...20000
        case .embaucher: 1520...2600
        }
    }
    public var pas: Double { genre == .embaucher ? 20 : 100 }

    /// Dans combien de jours, et combien.
    var sorties: [(Int, Double)] {
        let v = Double(euros)
        switch genre {
        // Se verser de l'argent coûte aussi des cotisations, un peu plus tard.
        case .verser: return [(2, v), (23, v * 0.45)]
        case .acheter: return pret ? [(44, mensualite), (77, mensualite)] : [(13, v)]
        case .embaucher:
            let charges = Double(Self.cout(net: euros)) - v
            return [(44, v), (61, charges), (77, v), (92, charges)]
        }
    }

    /// Quatre ans, à 4,2 % par an.
    public var mensualite: Double { Double(euros) * 0.0035 / (1 - pow(1.0035, -48)) }

    /// Ce que coûte un salaire par mois à un petit restaurant, réduction de cotisations comprise. À dix euros près : une estimation.
    public static func cout(net: Int) -> Int {
        let brut = Double(net) / 0.7925, plafond = max(0, 1.5 * 1823.03 / brut - 0.5)
        let reduction = min(0.3981, 0.02 + 0.3781 * pow(plafond, 1.75))
        return Int(((brut * (1.429 - reduction) + 25) / 10).rounded()) * 10
    }
}

extension Argent {
    /// Ce qui part dans les cinq semaines qui viennent : aussi loin que la liste du cabinet.
    public func promis(_ aujourdhui: Jour) -> Montant {
        aPayer.filter { $0.jour.depuis(aujourdhui) <= 35 }.map(\.montant).reduce(.zero, +)
    }
    public func aVous(_ aujourdhui: Jour) -> Montant { Montant(centimes: solde.centimes - promis(aujourdhui).centimes) }

    public var dues: [Avance] { avances.filter { $0.remboursee != true } }
    public var du: Montant { dues.map(\.montant).reduce(.zero, +) }
    /// Des kilomètres au barème des impôts.
    public func indemnite(_ kilometres: Int) -> Montant { Montant(centimes: Int((Double(kilometres * bareme) / 10).rounded())) }
}

extension Rampe {
    /// Une diode par tranche du compte : en jaune ce qui est promis, en vert ce qui est à vous.
    public init(_ a: Argent, aujourdhui: Jour) {
        let n = 36, promis = a.promis(aujourdhui).centimes
        let jaunes = a.solde.centimes > 0 ? max(0, min(n, promis * n / a.solde.centimes)) : n
        self.init(diodes: Array(repeating: .promise, count: jaunes) + Array(repeating: .pleine, count: n - jaunes), sujet: .argent, legende: Textes.Argent.promis(a.promis(aujourdhui)))
    }
}

extension Rampe {
    /// Ce qui est lu d'un document à signer.
    public init(lues: Int, sur pages: Int) {
        let n = 36, faites = pages > 0 ? min(n, lues * n / pages) : 0
        self.init(diodes: Array(repeating: .pleine, count: faites) + Array(repeating: .vide, count: n - faites), sujet: .lecture, legende: Textes.Signature.vues(lues, sur: pages))
    }
}
