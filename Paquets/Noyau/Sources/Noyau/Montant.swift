/// Une somme en euros, gardée en centimes : un rapprochement se fait au centime, jamais avec une virgule flottante.
public struct Montant: Hashable, Comparable, Sendable {
    public let centimes: Int

    public init(centimes: Int) { self.centimes = centimes }
    public init(euros: Int) { centimes = euros * 100 }

    public static let zero = Montant(centimes: 0)
    public static func < (a: Montant, b: Montant) -> Bool { a.centimes < b.centimes }
    public static func + (a: Montant, b: Montant) -> Montant { Montant(centimes: a.centimes + b.centimes) }

    /// « 1 240,00 € »
    public var complet: String {
        let c = abs(centimes) % 100
        return signe + Self.milliers(abs(centimes) / 100) + "," + (c < 10 ? "0" : "") + String(c) + Typo.fixe + "€"
    }

    /// « 1 240 € » quand la somme tombe juste, sinon arrondie à l'euro : pour les grosses sommes et les titres.
    public var rond: String {
        signe + Self.milliers((abs(centimes) + 50) / 100) + Typo.fixe + "€"
    }

    /// La même, telle que `rond` l'écrit : l'écran du robot ne montre pas de centimes que sa phrase ne dit pas.
    public var arrondi: Montant { Montant(euros: (centimes + (centimes < 0 ? -50 : 50)) / 100) }

    private var signe: String { centimes < 0 ? "–" + Typo.fixe : "" }

    /// « 1 240 »
    public static func milliers(_ n: Int) -> String {
        let chiffres = String(abs(n))
        var texte = ""
        for (i, c) in chiffres.enumerated() {
            if i > 0, (chiffres.count - i).isMultiple(of: 3) { texte += Typo.fixe }
            texte.append(c)
        }
        return (n < 0 ? "–" + Typo.fixe : "") + texte
    }
}

extension Montant {
    /// Lit « 1 240,00 € », « 1.240,00 », « 1240.5 », « 214,60 EUR ». Rend `nil` si ce n'est pas une somme.
    public init?(lu texte: String) {
        var reste = texte.lowercased()
        for mot in ["euros", "euro", "eur"] where reste.hasSuffix(mot) { reste.removeLast(mot.count) }
        reste.removeAll { $0.isWhitespace || $0 == "€" || $0 == "*" || $0 == "'" }
        var negatif = false
        if let premier = reste.first, ["-", "\u{2013}", "\u{2014}"].contains(premier) {
            negatif = true
            reste.removeFirst()
        }
        guard let premier = reste.first, premier.isNumber,
              reste.allSatisfy({ ("0"..."9").contains($0) || $0 == "," || $0 == "." }) else { return nil }

        let groupes = reste.split(omittingEmptySubsequences: false) { $0 == "," || $0 == "." }
        guard !groupes.contains(where: \.isEmpty), reste.count <= 13 else { return nil }
        var euros = groupes[...], decimales = "00"
        if groupes.count > 1, let fin = groupes.last, fin.count <= 2 {
            decimales = fin.count == 1 ? fin + "0" : String(fin)
            euros = groupes.dropLast()
        }
        // Au-delà du premier, chaque groupe est un paquet de trois chiffres : « 1.240 », pas « 12.34.56 ».
        guard euros.dropFirst().allSatisfy({ $0.count == 3 }), euros.count == 1 || euros[0].count <= 3,
              let entier = Int(euros.joined()), let cent = Int(decimales) else { return nil }
        self.init(centimes: (negatif ? -1 : 1) * (entier * 100 + cent))
    }
}

/// Le contrat échange des centimes entiers.
extension Montant: Codable {
    public init(from decoder: any Decoder) throws {
        centimes = try decoder.singleValueContainer().decode(Int.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(centimes)
    }
}

/// Les espaces qui ne se coupent pas en fin de ligne.
public enum Typo {
    public static let fixe = "\u{a0}"

    /// Un texte venu du cabinet, tel qu'il se montre : « 1 312 € ? » reste entier, une adresse ne se coupe pas à son tiret, et
    /// l'apostrophe droite d'un clavier d'ordinateur se montre comme les autres.
    /// Pour l'écran seulement : ce qui se copie ou s'envoie garde ses vrais signes.
    public static func afficher(_ texte: String) -> String {
        t(texte.replacing("'", with: "’")).replacing("-", with: "-\u{2060}")
    }
}
