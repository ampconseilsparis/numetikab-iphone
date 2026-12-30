// Ce qui se calcule à partir de la liste du serveur : l'ordre des lignes, ce qui reste, où en est l'année.

extension Fournisseur {
    /// Les papiers que le client peut encore envoyer.
    public var manquants: [Paiement] { paiements.filter { $0.etat == nil } }

    /// Ce que pèsent les papiers qui manquent. Vide pour un relevé, qui n'a pas de montant.
    public var montantManquant: Montant? {
        let sommes = manquants.compactMap(\.montant)
        return sommes.isEmpty ? nil : sommes.reduce(.zero, +)
    }
}

public enum Regroupement {
    /// Une ligne par fournisseur, les plus gros montants d'abord. Le relevé passe devant : sans lui, rien ne se vérifie.
    public static func ranger(_ liste: [Fournisseur]) -> [Fournisseur] {
        var groupes: [Fournisseur] = [], rang: [String: Int] = [:]
        for f in liste {
            let cle = f.nature == .releve ? "releve " + f.id : clef(f.nom)
            if let i = rang[cle] {
                groupes[i].paiements += f.paiements
            } else {
                rang[cle] = groupes.count
                groupes.append(f)
            }
        }
        for i in groupes.indices {
            groupes[i].paiements.sort { ($0.jour?.rang ?? 0, $0.id) < ($1.jour?.rang ?? 0, $1.id) }
        }
        return groupes.enumerated().sorted { a, b in
            let (x, y) = (a.element, b.element)
            if (x.nature == .releve) != (y.nature == .releve) { return x.nature == .releve }
            let (m, n) = (x.montantManquant ?? .zero, y.montantManquant ?? .zero)
            return m == n ? a.offset < b.offset : m > n
        }.map { $0.element }
    }

    /// « SARL Halles Moreau » et « HALLES MOREAU » sont le même fournisseur.
    static func clef(_ nom: String) -> String {
        let formes: Set<String> = ["sarl", "sas", "sasu", "eurl", "sa", "sci", "snc", "ets", "etablissements", "societe", "ste"]
        return nom.mots.filter { !formes.contains($0) }.joined(separator: " ")
    }
}

extension String {
    /// Les mots, sans accent, sans majuscule, sans ponctuation.
    var mots: [String] { simplifie.split { !($0.isLetter || $0.isNumber) }.map(String.init) }
}

extension MoisEnCours {
    /// Les lignes de « À envoyer ».
    public var aEnvoyer: [Fournisseur] { Regroupement.ranger(fournisseurs).filter { !$0.manquants.isEmpty } }
    /// Combien de papiers manquent encore.
    public var reste: Int { fournisseurs.reduce(0) { $0 + $1.manquants.count } }
    /// Ceux qui ne viendront pas, mais dont le cabinet sait quoi faire.
    public var expliques: Int {
        fournisseurs.flatMap(\.paiements).reduce(0) { n, p in
            if case .explique = p.etat { n + 1 } else { n }
        }
    }
    public var recus: Int { max(0, attendus - reste - expliques) }
    public var questionOuverte: Bool { question.map { $0.reponse == nil } ?? false }
    public var fini: Bool { reste == 0 && !questionOuverte }

    public mutating func noter(_ etat: EtatPaiement?, pour paiement: Paiement.ID) {
        for i in fournisseurs.indices {
            for j in fournisseurs[i].paiements.indices where fournisseurs[i].paiements[j].id == paiement {
                fournisseurs[i].paiements[j].etat = etat
            }
        }
    }
}

extension MoisEnCours {
    /// Les papiers qui viendront sans le client le mois prochain, avec ce qu'il vient de confier à l'application.
    public var sansVousBientot: Int { min(attendus, sansVous + propositions.filter(\.acceptee).reduce(0) { $0 + $1.parMois }) }
    /// Ce qu'il prend lui-même aujourd'hui, et ce qu'il lui restera à prendre.
    public var aPrendre: Int { attendus - sansVous }
    public var encoreAPrendre: Int { attendus - sansVousBientot }
}

/// La rampe sous la tête du robot : une diode par papier attendu.
public struct Rampe: Hashable, Sendable {
    public enum Diode: Hashable, Sendable { case pleine, neuve, expliquee, vide }
    public let diodes: [Diode]
    public let legende: String

    /// Au-delà, une diode vaut plusieurs papiers.
    public static let places = 40

    /// `neufs` : ceux qui viennent d'arriver, ils brillent.
    public init(_ m: MoisEnCours, neufs: Int = 0) {
        diodes = Self.ranger(pleins: m.recus, neufs: neufs, expliques: m.expliques, sur: m.attendus)
        legende = Textes.Factures.avancee(recus: m.recus, attendus: m.attendus, sansVous: m.sansVous, expliques: m.expliques)
    }

    /// Le mois prochain, si ces fournisseurs passent par l'application.
    public init(promesse m: MoisEnCours, mois: Int) {
        diodes = Self.ranger(pleins: m.sansVousBientot, neufs: m.sansVousBientot - m.sansVous, expliques: 0, sur: m.attendus)
        legende = Textes.Factures.promesse(mois: mois, m.sansVousBientot, sur: m.attendus)
    }

    /// Un mois incomplet garde toujours au moins une diode vide, même quand une diode vaut plusieurs papiers.
    static func ranger(pleins: Int, neufs: Int, expliques: Int, sur attendus: Int) -> [Diode] {
        guard attendus > 0 else { return [] }
        let n = min(attendus, places), part = { (x: Int) in attendus <= places ? x : x * n / attendus }
        let la = min(n, part(pleins)), neuves = min(la, attendus <= places ? neufs : neufs > 0 ? max(1, part(neufs)) : 0)
        let dites = pleins + expliques >= attendus ? n - la : min(n - la, part(expliques))
        return Array(repeating: .pleine, count: la - neuves) + Array(repeating: .neuve, count: neuves)
            + Array(repeating: .expliquee, count: dites) + Array(repeating: .vide, count: n - la - dites)
    }
}

extension BilanEnCours {
    private func estRegle(_ g: Geste) -> Bool { g.etat == .recu || g.etat == .force }

    /// Les gestes que le client n'a pas encore faits.
    public var aFaire: [Geste] { gestes.filter { $0.etat == nil } }
    public var demandes: [Geste] { gestes.filter { $0.etat == .demande } }
    public var fini: Bool { gestes.allSatisfy(estRegle) }

    /// Combien de factures ces gestes retrouvent, petits tickets compris.
    public var facturesManquantes: Int { aFaire.reduce(petits?.nombre ?? 0) { $0 + $1.nombre } }

    /// La part des dépenses de l'année qui a son papier, de 0 à 100. Cent seulement quand tout est réglé.
    public var pourcentage: Int {
        guard !fini else { return 100 }
        guard total.centimes > 0 else { return 0 }
        return min(99, max(0, Int((Double(acquis.centimes) / Double(total.centimes) * 100).rounded())))
    }

    /// Les dépenses qui ont leur papier, ou dont le client a dit qu'il n'en aurait pas.
    private var acquis: Montant {
        let manque = gestes.reduce(petits?.montant ?? .zero) { estRegle($1) ? $0 : $0 + $1.montant }
        return Montant(centimes: max(0, total.centimes - manque.centimes))
    }

    public struct Troncon: Hashable, Sendable {
        public enum Genre: Hashable, Sendable { case la, demande, prochain, reste }
        public let genre: Genre
        /// Le début et la fin, de 0 à 1.
        public let debut: Double
        public let fin: Double
    }

    /// La route de l'année : ce qui est là, ce qui est demandé, le prochain geste, le reste.
    public var route: [Troncon] {
        guard total.centimes > 0 else { return [] }
        let demande = demandes.reduce(Montant.zero) { $0 + $1.montant }
        var parts: [(Troncon.Genre, Montant)] = [(.la, fini ? total : acquis), (.demande, demande)]
        for (i, g) in aFaire.enumerated() { parts.append((i == 0 ? .prochain : .reste, g.montant)) }
        if !fini, let petits { parts.append((.reste, petits.montant)) }
        var debut = 0.0
        return parts.compactMap { genre, m in
            guard m.centimes > 0 else { return nil }
            let fin = min(1, debut + Double(m.centimes) / Double(total.centimes))
            defer { debut = fin }
            return Troncon(genre: genre, debut: debut, fin: fin)
        }
    }

    /// Où se tient le robot : au bout de ce qui est là.
    public var avancee: Double { fini ? 1 : Double(acquis.centimes) / Double(max(1, total.centimes)) }

    public mutating func noter(_ etat: Geste.Etat?, pour geste: Geste.ID, a moment: Moment? = nil) {
        guard let i = gestes.firstIndex(where: { $0.id == geste }) else { return }
        gestes[i].etat = etat
        if etat == .demande { gestes[i].demandeLe = moment }
    }
}
