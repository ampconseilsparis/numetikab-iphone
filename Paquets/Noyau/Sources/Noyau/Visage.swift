import Foundation

/// Ce que montre l'écran du robot. Tout est dessiné avec des diodes, 49 sur 21.
public enum Visage: Hashable, Sendable {
    /// Deux yeux. Sans direction, il suit le doigt.
    case yeux(Regard? = nil)
    /// Il parcourt un papier des yeux.
    case lire
    /// Une somme. Sans somme, des chiffres défilent.
    case calcul(String? = nil)
    case page, mail, content, desole
    case date(Int)
}

public struct Regard: Hashable, Sendable {
    public var x: Int
    public var y: Int
    public init(_ x: Int, _ y: Int) {
        self.x = x
        self.y = y
    }
    public static let droit = Regard(0, 0)
    public static let bas = Regard(0, 5)
    public static let papier = Regard(4, 3)
}

/// Une phrase du robot, et la tête qu'il fait en la disant.
public struct Parole: Hashable, Sendable {
    public var texte: String
    public var visage: Visage
    public init(_ texte: String, _ visage: Visage = .yeux()) {
        self.texte = texte
        self.visage = visage
    }
}

public struct Diode: Hashable, Sendable {
    public let x: Int
    public let y: Int
}

extension Visage {
    public static let colonnes = 49
    public static let rangs = 21
    /// La cadence des visages animés.
    public static let cadence = 0.09

    /// Ce visage bouge-t-il tout seul ?
    public var bouge: Bool {
        switch self {
        case .lire, .page, .mail: true
        case .calcul(let montant): montant == nil
        default: false
        }
    }

    /// Le moment où un visage animé est complet : c'est l'image fixe quand les mouvements sont coupés.
    public static let pose = 2.6

    /// Les diodes allumées après `temps` secondes.
    public func diodes(temps: Double = pose, regard: Regard = .droit, cligne: Bool = false) -> [Diode] {
        var p = Pinceau()
        let tic = Int((temps / Self.cadence).rounded(.down))
        switch self {
        case .yeux(let vers):
            let r = vers ?? regard
            p.yeux(Double(r.x), Double(r.y), hauteur: cligne ? 2 : 9)
        case .lire:
            p.yeux(-5 + Double(tic % 7) * 1.7, Double((tic / 7) % 3 - 1), hauteur: 5)
        case .calcul(let montant):
            p.mot(montant ?? Self.chiffresQuiDefilent(tic))
        case .page:
            let part = min(1, temps.truncatingRemainder(dividingBy: 3.6) / 2.6)
            p.cadre(16, 0, 16, 20, part * 2.4)
            for (k, y) in [4, 7, 10, 13, 16].enumerated() {
                let q = max(0, min(1, part * 7 - 1.4 - Double(k)))
                if q > 0 { p.ligne(19, y, k == 0 ? 24 : 29, y, part: q) }
            }
        case .mail:
            let part = min(1, temps.truncatingRemainder(dividingBy: 3) / 1.6)
            p.cadre(11, 3, 26, 14, part * 1.6)
            if part > 0.5 {
                p.ligne(11, 3, 24, 11, part: min(1, part * 2 - 1))
                p.ligne(37, 3, 24, 11, part: min(1, part * 2 - 1))
            }
        case .date(let jour):
            p.cadre(12, 3, 24, 16, 1)
            p.bloc(12, 3, 25, 3)
            for x in [17, 30] { p.bloc(x, 1, 2, 2) }
            let texte = String(jour)
            for (k, c) in texte.enumerated() { p.signe(c, x: (texte.count > 1 ? 18 : 22) + k * 7, y: 9) }
        case .content:
            for c in [14, 34] {
                p.bloc(c - 2, 5, 5, 2)
                p.bloc(c - 3, 6, 7, 1)
                p.bloc(c - 4, 7, 2, 3)
                p.bloc(c + 3, 7, 2, 3)
            }
            for (x, y) in [(19, 14), (20, 15), (21, 16), (22, 16), (23, 17), (24, 17), (25, 17), (26, 16), (27, 16), (28, 15), (29, 14)] {
                p.point(x, y)
                p.point(x, y - 1)
            }
        case .desole:
            p.yeux(0, 1, hauteur: cligne ? 2 : 7)
            p.ligne(9, 3, 16, 1)
            p.ligne(39, 3, 32, 1)
        }
        return p.diodes
    }

    private static func chiffresQuiDefilent(_ tic: Int) -> String {
        let c = (0..<4).map { String((tic * 7 + $0 * 3) % 10) }
        return c[0] + " " + c[1...].joined()
    }
}

/// Allume des diodes : un point, un bloc, une ligne, un chiffre.
struct Pinceau {
    private(set) var diodes: [Diode] = []
    private var allumees: Set<Diode> = []

    mutating func point(_ x: Int, _ y: Int) {
        let d = Diode(x: x, y: y)
        guard (0..<Visage.colonnes).contains(x), (0..<Visage.rangs).contains(y), allumees.insert(d).inserted else { return }
        diodes.append(d)
    }

    mutating func bloc(_ x: Double, _ y: Double, _ largeur: Int, _ hauteur: Int, rond: Bool = false) {
        for i in 0..<largeur {
            for j in 0..<hauteur {
                let coin = (i == 0 || i == largeur - 1) && (j == 0 || j == hauteur - 1)
                if !(rond && coin) { point(Self.arrondi(x + Double(i)), Self.arrondi(y + Double(j))) }
            }
        }
    }

    mutating func bloc(_ x: Int, _ y: Int, _ largeur: Int, _ hauteur: Int) { bloc(Double(x), Double(y), largeur, hauteur) }

    /// Une ligne tracée jusqu'à `part` de sa longueur.
    mutating func ligne(_ x1: Int, _ y1: Int, _ x2: Int, _ y2: Int, part: Double = 1) {
        let n = max(abs(x2 - x1), abs(y2 - y1), 1)
        for i in 0...n where Double(i) <= Double(n) * part {
            let t = Double(i) / Double(n)
            point(Self.arrondi(Double(x1) + Double(x2 - x1) * t), Self.arrondi(Double(y1) + Double(y2 - y1) * t))
        }
    }

    /// Un rectangle dont le trait fait le tour.
    mutating func cadre(_ x: Int, _ y: Int, _ l: Int, _ h: Int, _ part: Double) {
        let cotes = [(x, y, x + l, y), (x + l, y, x + l, y + h), (x + l, y + h, x, y + h), (x, y + h, x, y)]
        for (k, c) in cotes.enumerated() where k == 0 || part > Double(k) * 0.25 {
            ligne(c.0, c.1, c.2, c.3, part: min(1, (part - Double(k) * 0.25) * 4))
        }
    }

    mutating func yeux(_ dx: Double, _ dy: Double, hauteur: Int) {
        for centre in [14.0, 34.0] { bloc(centre + dx - 3, 9 + dy - Double(hauteur - 1) / 2, 7, hauteur, rond: hauteur > 2) }
    }

    /// Un chiffre de 5 sur 7. En grand, un rang sur deux est doublé.
    mutating func signe(_ c: Character, x: Int, y: Int, grand: Bool = false) {
        guard let dessin = Self.signes[c] else { return }
        var yy = y
        for rang in 0..<7 {
            for _ in 0..<(grand && rang.isMultiple(of: 2) ? 2 : 1) {
                for i in 0..<5 where dessin[rang * 5 + i] { point(x + i, yy) }
                yy += 1
            }
        }
    }

    mutating func mot(_ texte: String) {
        var x = Int((Double(Visage.colonnes - Self.largeur(texte)) / 2).rounded(.down))
        for c in texte {
            if c == "," {
                bloc(x, 14, 2, 2)
                point(x, 16)
                x += 3
            } else if c.isWhitespace {
                x += 2
            } else {
                signe(c, x: x, y: 5, grand: true)
                x += 6
            }
        }
    }

    static func largeur(_ texte: String) -> Int {
        texte.reduce(-1) { $0 + ($1.isWhitespace ? 2 : $1 == "," ? 3 : 6) }
    }

    /// Une demie monte toujours : le même arrondi que les maquettes.
    private static func arrondi(_ v: Double) -> Int { Int((v + 0.5).rounded(.down)) }

    private static let signes: [Character: [Bool]] = [
        "0": "01110100011000110001100011000101110", "1": "00100011000010000100001000010001110",
        "2": "01110100010000100110010001000011111", "3": "11111000100010000010000011000101110",
        "4": "00010001100101010010111110001000010", "5": "11111100001111000001000011000101110",
        "6": "00110010001000011110100011000101110", "7": "11111000010001000100010000100001000",
        "8": "01110100011000101110100011000101110", "9": "01110100011000101111000010001001100",
        "€": "00110010011110001000111000100100110", "+": "00000001000010011111001000010000000",
        "–": "00000000000000011111000000000000000", "%": "11000110010001000100010001001100011",
        "/": "00001000010001000100010001000010000",
    ].mapValues { $0.map { $0 == "1" } }
}

/// Le contrat écrit « {"dit": "…", "visage": "calcul", "montant": "612 €"} ».
extension Parole: Codable {
    enum Cles: String, CodingKey { case dit, visage, montant, jour }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Cles.self)
        texte = try c.decode(String.self, forKey: .dit)
        switch try c.decodeIfPresent(String.self, forKey: .visage) ?? "yeux" {
        case "calcul": visage = .calcul(try c.decodeIfPresent(String.self, forKey: .montant))
        case "date": visage = .date(try c.decode(Int.self, forKey: .jour))
        case "lire": visage = .lire
        case "page": visage = .page
        case "mail": visage = .mail
        case "content": visage = .content
        case "desole": visage = .desole
        // Un visage que cette version ne connaît pas encore : il regarde, c'est tout.
        default: visage = .yeux()
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Cles.self)
        try c.encode(texte, forKey: .dit)
        switch visage {
        case .yeux: try c.encode("yeux", forKey: .visage)
        case .lire: try c.encode("lire", forKey: .visage)
        case .page: try c.encode("page", forKey: .visage)
        case .mail: try c.encode("mail", forKey: .visage)
        case .content: try c.encode("content", forKey: .visage)
        case .desole: try c.encode("desole", forKey: .visage)
        case .calcul(let montant):
            try c.encode("calcul", forKey: .visage)
            try c.encodeIfPresent(montant, forKey: .montant)
        case .date(let jour):
            try c.encode("date", forKey: .visage)
            try c.encode(jour, forKey: .jour)
        }
    }
}
