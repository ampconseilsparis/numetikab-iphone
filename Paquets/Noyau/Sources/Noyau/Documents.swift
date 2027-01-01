/// Un document de la société : ni un achat, ni une lettre. Il se reconnaît à son titre, et c'est par lui qu'il rejoint ce que le cabinet demande.
public enum SorteDeDocument: Hashable, Sendable, CaseIterable {
    // Les plus précis d'abord : une attestation d'assurance est aussi une attestation.
    case kbis, carteGrise, rib, vigilance, fiscale, assurance, location, pret, bail, identite, statuts, assemblee, cfe, fonciere, contrat, attestation

    /// Les mots d'un titre, tous sur la même ligne.
    private var titres: [[String]] {
        switch self {
        case .kbis: [["kbis"], ["extrait", "kbis"], ["extrait", "bis"], ["extrait", "immatriculation"]]
        case .carteGrise: [["carte", "grise"], ["certificat", "immatriculation"]]
        case .rib: [["rib"], ["identite", "bancaire"]]
        case .vigilance: [["attestation", "vigilance"], ["attestation", "urssaf"], ["attestation", "declarations", "sociales"]]
        case .fiscale: [["attestation", "fiscale"], ["regularite", "fiscale"]]
        case .assurance: [["attestation", "assurance"], ["attestation", "responsabilite"], ["attestation", "decennale"]]
        case .location: [["contrat", "location"], ["location", "longue", "duree"], ["credit", "bail"]]
        case .pret: [["contrat", "pret"], ["offre", "pret"], ["contrat", "credit"], ["tableau", "amortissement"]]
        case .bail: [["bail", "commercial"], ["bail", "professionnel"], ["bail", "habitation"], ["contrat", "bail"], ["avenant", "bail"]]
        case .identite: [["passeport"], ["carte", "identite"], ["titre", "sejour"], ["permis", "conduire"]]
        case .statuts: [["statuts"], ["statuts", "societe"], ["statuts", "jour"]]
        case .assemblee: [["proces", "verbal"], ["assemblee", "generale"]]
        case .cfe: [["cfe"], ["cotisation", "fonciere", "entreprises"]]
        case .fonciere: [["taxe", "fonciere"], ["taxes", "foncieres"]]
        case .contrat: [["contrat", "travail"], ["contrat", "assurance"], ["contrat", "abonnement"], ["contrat", "maintenance"], ["contrat", "entretien"], ["contrat", "prestation"]]
        case .attestation: [["attestation"]]
        }
    }

    /// Un de ces mots dans la demande du cabinet suffit : « Assurance du camion ».
    private var demandes: Set<String> {
        switch self {
        case .assurance: ["assurance", "assurances", "decennale"]
        case .vigilance: ["vigilance", "urssaf"]
        case .fiscale: ["fiscale"]
        case .location: ["location", "leasing"]
        case .pret: ["pret", "emprunt", "credit", "amortissement"]
        case .bail: ["bail"]
        case .identite: ["identite"]
        case .assemblee: ["assemblee"]
        case .contrat: ["contrat"]
        default: []
        }
    }

    /// Ce que dit tout document de cette sorte : ces mots-là ne distinguent pas l'assurance du camion de celle des locaux.
    var communs: Set<String> { demandes.union(titres.joined()) }

    /// Une seule feuille : il part sans attendre la suivante, et « Page 2 » reste à portée de main.
    public var tientSurUnePage: Bool { [.rib, .carteGrise, .vigilance, .fiscale, .assurance, .attestation].contains(self) }

    /// Un RIB en haut d'une note à payer n'est pas le papier : celui qui a un total est un achat.
    var naPasDeTotal: Bool { self == .rib || self == .identite }

    /// Un avis d'impôt se paie : sans demande du cabinet, il part comme une lettre.
    var estUneLettre: Bool { self == .cfe || self == .fonciere }

    /// Ce que le cabinet demande, d'après le nom qu'il lui a donné.
    public init?(demande nom: String) {
        let mots = Set(nom.mots)
        guard let sorte = Self.allCases.first(where: { $0.titres.contains { mots.isSuperset(of: $0) } })
            ?? Self.allCases.first(where: { !$0.demandes.isDisjoint(with: mots) }) else { return nil }
        self = sorte
    }

    /// Ce qu'un papier dit être, et la ligne où il le dit. Un titre d'un seul mot est presque seul sur sa ligne : « RIB » s'écrit aussi au pied d'une facture.
    static func lire(_ lignes: [[String]]) -> (sorte: Self, rang: Int)? {
        for (rang, mots) in lignes.prefix(12).enumerated() where mots.count <= 12 {
            let ecrits = Set(mots)
            if let sorte = allCases.first(where: { $0.titres.contains { ecrits.isSuperset(of: $0) && ($0.count > 1 || mots.count <= 4) } }) { return (sorte, rang) }
        }
        return nil
    }
}
