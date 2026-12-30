/// Ce qu'une page dit de la suite : « Page 1 sur 3 », « À reporter ». Ne sert qu'au moment de la photo, le cabinet reçoit le papier entier.
public struct Folio: Hashable, Sendable {
    public var numero: Int?
    public var sur: Int?
    /// « À reporter », « Suite page suivante »
    public var suite: Bool
    /// Une facture dont le total n'est pas écrit là.
    public var sansTotal: Bool

    public init(numero: Int? = nil, sur: Int? = nil, suite: Bool = false, sansTotal: Bool = false) {
        self.numero = numero
        self.sur = sur
        self.suite = suite
        self.sansTotal = sansTotal
    }
}

/// Ce qui manque encore à un papier, d'après les pages qu'on a.
public enum Reste: Hashable, Sendable {
    /// Rien n'annonce une autre page.
    case rien
    /// « Page 1 sur 3 » : il manque celle-ci.
    case page(Int, sur: Int)
    /// Il y en a une autre, sans dire combien.
    case autre
    /// Une facture, et son total n'est encore nulle part.
    case total
    /// Toutes les pages qu'il annonce sont là.
    case complet

    public init(apres folios: [Folio]) {
        let sur = folios.compactMap(\.sur).max(), vues = Set(folios.compactMap(\.numero))
        if let sur, sur > 1 {
            // Une page dont le numéro ne se lit pas compte quand même. La même prise deux fois, non.
            let combien = vues.count + folios.count { $0.numero == nil }
            self = combien >= sur ? .complet : .page((1...sur).first { !vues.contains($0) } ?? combien + 1, sur: sur)
        } else if folios.last?.suite == true {
            self = .autre
        } else {
            self = sur == nil && !folios.isEmpty && folios.allSatisfy(\.sansTotal) ? .total : .rien
        }
    }

    public var attend: Bool {
        switch self {
        case .page, .autre, .total: true
        case .rien, .complet: false
        }
    }
}

extension Lecture {
    /// Plusieurs pages, un seul papier : son nom est sur la première, son total sur la dernière.
    public init(pages: [[String]], connus: [String] = []) {
        self.init(lignes: pages.flatMap(\.self), connus: connus)
        folio = Folio()
    }

    /// Cette page suit-elle l'autre, sur le même papier ?
    public func suit(_ avant: Lecture) -> Bool {
        if autreNumero(que: avant) { return false }
        if let a = avant.folio.numero, let b = folio.numero { return b == a + 1 && folio.sur == avant.folio.sur }
        return avant.folio.suite || (avant.folio.sansTotal && numero != nil && numero == avant.numero)
    }

    /// Deux numéros de facture différents : ce n'est pas le même papier.
    public func autreNumero(que avant: Lecture) -> Bool {
        guard let a = avant.numero, let b = numero else { return false }
        return a != b
    }
}

extension Folio {
    init(lignes: [String], sansTotal: Bool) {
        self.init(sansTotal: sansTotal)
        for ligne in lignes {
            if numero == nil, let m = ligne.firstMatch(of: #/\b(?:page|folio|feuille|feuillet)\s*(?:n\s?[°o]\s?)?:?\s*(\d{1,2})(?:\s*(?:/|sur|de|of)\s*(\d{1,2}))?(?![\d/])/#), let n = Int(m.1), n > 0 {
                numero = n
                if let total = m.2.flatMap({ Int($0) }), total >= n, total <= FileEnvoi.pagesMax { sur = total }
            }
            let serree = ligne.filter { !$0.isWhitespace }
            if ["a reporter", "page suivante", "suite au verso", "suite au dos", "tournez", "tsvp"].contains(where: { ligne.contains($0) }) || [".../...", "…/…"].contains(serree) {
                suite = true
            }
        }
    }
}
