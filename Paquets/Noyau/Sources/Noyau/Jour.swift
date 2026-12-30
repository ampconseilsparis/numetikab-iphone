/// Un jour du calendrier, sans heure ni fuseau : la date écrite sur un papier.
public struct Jour: Hashable, Comparable, Sendable {
    public let annee: Int
    public let mois: Int
    public let jour: Int

    public init?(annee: Int, mois: Int, jour: Int) {
        guard (2000...2100).contains(annee), (1...12).contains(mois), jour >= 1, jour <= Self.longueur(mois, annee) else { return nil }
        self.annee = annee
        self.mois = mois
        self.jour = jour
    }

    static func longueur(_ mois: Int, _ annee: Int) -> Int {
        switch mois {
        case 2: annee.isMultiple(of: 4) && (!annee.isMultiple(of: 100) || annee.isMultiple(of: 400)) ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }

    public static func < (a: Jour, b: Jour) -> Bool { a.rang < b.rang }

    /// Le nombre de jours depuis une date fixe : l'écart entre deux papiers est une simple soustraction.
    var rang: Int {
        let a = mois <= 2 ? annee - 1 : annee, m = (mois + 9) % 12
        return 365 * a + a / 4 - a / 100 + a / 400 + (153 * m + 2) / 5 + jour
    }

    /// Le nombre de jours de `autre` jusqu'à ce jour.
    public func depuis(_ autre: Jour) -> Int { rang - autre.rang }

    // MARK: Écrire

    public static let moisEntiers = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
    static let moisCourts = ["janv.", "févr.", "mars", "avril", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."]

    /// « décembre », avec un nombre de 1 à 12.
    public static func nom(duMois mois: Int) -> String { moisEntiers[max(1, min(12, mois)) - 1] }

    private var numero: String { jour == 1 ? "1er" : String(jour) }
    /// « 4 décembre »
    public var long: String { numero + Typo.fixe + Self.nom(duMois: mois) }
    /// « 4 déc. »
    public var court: String { numero + Typo.fixe + Self.moisCourts[mois - 1] }
    /// « 4 décembre 2026 »
    public var complet: String { long + Typo.fixe + String(annee) }
}

extension Jour {
    /// Lit « 08/07/26 », « 8.7.2026 », « 2026-07-08 », « 8 juillet 2026 », « 08 JUIL 26 », où qu'elle soit dans la ligne.
    public init?(lu ligne: String) {
        // « 14:12:07 » est une heure : on la soude pour ne pas y voir une date.
        let texte = String(ligne.simplifie.map { $0 == ":" ? "h" : $0 })
        let mots = texte.split { !($0.isLetter || $0.isNumber) }.map(String.init)
        for i in mots.indices where i + 2 < mots.count {
            let (a, b, c) = (mots[i], mots[i + 1], mots[i + 2])
            guard let premier = Int(a.hasSuffix("er") ? String(a.dropLast(2)) : a), let dernier = Int(c) else { continue }
            if let milieu = Int(b) {
                if a.count == 4, c.count <= 2, let j = Jour(annee: premier, mois: milieu, jour: dernier) { self = j; return }
                if a.count <= 2, b.count <= 2, c.count == 2 || c.count == 4,
                   let j = Jour(annee: c.count == 2 ? 2000 + dernier : dernier, mois: milieu, jour: premier) { self = j; return }
            } else if a.count <= 3, b.count >= 3, c.count == 2 || c.count == 4, let mois = Self.mois(nomme: b),
                      let j = Jour(annee: c.count == 2 ? 2000 + dernier : dernier, mois: mois, jour: premier) {
                self = j
                return
            }
        }
        return nil
    }

    /// « juil », « juillet », « dec » : le mois dont c'est le début, s'il n'y en a qu'un.
    static func mois(nomme mot: String) -> Int? {
        let debut = mot.simplifie
        guard debut.count >= 3 else { return nil }
        let candidats = moisEntiers.indices.filter { moisEntiers[$0].simplifie.hasPrefix(debut) }
        return candidats.count == 1 ? candidats[0] + 1 : nil
    }
}

/// Le contrat échange « 2026-12-04 ».
extension Jour: Codable {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        let texte = try c.decode(String.self), p = texte.split(separator: "-").compactMap { Int($0) }
        guard texte.count == 10, p.count == 3, let j = Jour(annee: p[0], mois: p[1], jour: p[2]) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "« \(texte) » n'est pas un jour")
        }
        self = j
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        let deux = { (n: Int) in (n < 10 ? "0" : "") + String(n) }
        try c.encode("\(annee)-\(deux(mois))-\(deux(jour))")
    }
}

extension String {
    /// Sans accent ni majuscule : « Relevé » et « RELEVE » se valent.
    public var simplifie: String {
        var texte = ""
        for c in lowercased() {
            switch c {
            case "à", "â", "ä", "á", "ã": texte.append("a")
            case "é", "è", "ê", "ë": texte.append("e")
            case "î", "ï", "í", "ì": texte.append("i")
            case "ô", "ö", "ó", "ò", "õ": texte.append("o")
            case "û", "ü", "ù", "ú": texte.append("u")
            case "ç": texte.append("c")
            case "ñ": texte.append("n")
            case "œ": texte += "oe"
            case "æ": texte += "ae"
            case "’", "ʼ", "‘": texte.append("'")
            default: texte.append(c)
            }
        }
        return texte
    }
}
