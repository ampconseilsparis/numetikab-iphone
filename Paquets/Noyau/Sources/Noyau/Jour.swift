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

    public var lendemain: Jour {
        Jour(annee: annee, mois: mois, jour: jour + 1) ?? Jour(annee: annee, mois: mois + 1, jour: 1) ?? Jour(annee: annee + 1, mois: 1, jour: 1) ?? self
    }

    public var veille: Jour {
        Jour(annee: annee, mois: mois, jour: jour - 1) ?? Self.fin(duMois: mois - 1, annee) ?? Self.fin(duMois: 12, annee - 1) ?? self
    }

    /// Tant de jours plus tard.
    public func plus(_ jours: Int) -> Jour { (0..<max(0, jours)).reduce(self) { j, _ in j.lendemain } }

    /// 1 le lundi, 7 le dimanche.
    public var jourDeSemaine: Int { (rang + 1) % 7 + 1 }

    /// Le même mois de la même année.
    public func memeMois(_ autre: Jour) -> Bool { mois == autre.mois && annee == autre.annee }

    /// Leur mois, s'ils en ont tous le même.
    public static func moisCommun(_ jours: [Jour]) -> Int? { jours.first.flatMap { un in jours.allSatisfy(un.memeMois) ? un.mois : nil } }

    /// Le dernier jour d'un mois : c'est la date d'un relevé.
    public static func fin(duMois mois: Int, _ annee: Int) -> Jour? { (1...12).contains(mois) ? Jour(annee: annee, mois: mois, jour: longueur(mois, annee)) : nil }

    /// Le 31 décembre au soir comme le 4 janvier, le dernier mois fini est décembre.
    static func dernierMoisFini(le jour: Jour) -> Jour {
        let ceMois = jour.jour >= longueur(jour.mois, jour.annee) - 2
        return (ceMois ? fin(duMois: jour.mois, jour.annee) : jour.mois == 1 ? fin(duMois: 12, jour.annee - 1) : fin(duMois: jour.mois - 1, jour.annee)) ?? jour
    }

    /// Le mois d'une période : celui où tombent le plus de ses jours. « Du 5 novembre au 5 décembre », c'est novembre.
    static func mois(de debut: Jour?, a fin: Jour) -> Jour {
        guard let debut, !debut.memeMois(fin), fin.depuis(debut) < 45, longueur(debut.mois, debut.annee) - debut.jour >= fin.jour else { return fin }
        return Self.fin(duMois: debut.mois, debut.annee) ?? fin
    }

    // MARK: Écrire

    public static let moisEntiers = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
    public static let moisCourts = ["janv.", "févr.", "mars", "avril", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."]

    /// « décembre », avec un nombre de 1 à 12.
    public static func nom(duMois mois: Int) -> String { moisEntiers[max(1, min(12, mois)) - 1] }

    /// « 1er », « 4 »
    var numero: String { jour == 1 ? "1er" : String(jour) }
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
        guard let premier = Self.tous(dans: ligne).first else { return nil }
        self = premier
    }

    /// Toutes les dates d'une ligne, de gauche à droite : « du 01/12/2026 au 31/12/2026 ».
    static func tous(dans ligne: String) -> [Jour] {
        // « 14:12:07 » est une heure : on la soude pour ne pas y voir une date.
        let texte = String(ligne.simplifie.map { $0 == ":" ? "h" : $0 })
        let mots = texte.split { !($0.isLetter || $0.isNumber) }.map(String.init)
        var jours: [Jour] = [], i = 0
        while i + 2 < mots.count {
            let trouve = lire(mots[i], mots[i + 1], mots[i + 2])
            if let trouve { jours.append(trouve) }
            i += trouve == nil ? 1 : 3
        }
        return jours
    }

    private static func lire(_ a: String, _ b: String, _ c: String) -> Jour? {
        guard let premier = lireNumero(a), let dernier = Int(c) else { return nil }
        let annee = c.count == 2 ? 2000 + dernier : dernier
        if let milieu = Int(b) {
            if a.count == 4, c.count <= 2, let j = Jour(annee: premier, mois: milieu, jour: dernier) { return j }
            guard a.count <= 2, b.count <= 2, c.count == 2 || c.count == 4 else { return nil }
            return Jour(annee: annee, mois: milieu, jour: premier)
        }
        guard a.count <= 3, b.count >= 3, c.count == 2 || c.count == 4, let mois = Self.mois(nomme: b) else { return nil }
        return Jour(annee: annee, mois: mois, jour: premier)
    }

    /// « 1er », « 04 »
    static func lireNumero(_ mot: String) -> Int? { Int(mot.hasSuffix("er") ? String(mot.dropLast(2)) : mot) }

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
