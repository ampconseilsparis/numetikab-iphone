/// Tout peut se forcer, mais jamais sans dire ce qu'on y perd.
public struct Alerte: Hashable, Sendable, Identifiable {
    public enum Genre: Hashable, Sendable {
        /// Ce que ça coûte.
        case perte
        /// Ce qui reste possible ensuite.
        case rattrapage
    }

    public let genre: Genre
    public let texte: String
    public var id: String { texte }
}

public enum PasserOutre {
    /// Au-dessus, la personne qui suit le dossier regarde d'abord.
    public static let seuilRelecture = Montant(euros: 2_000)
    /// En dessous, l'application ne réclame rien.
    public static let seuilReclame = Montant(euros: 50)

    /// Faut-il que le cabinet regarde avant de continuer sans facture ?
    public static func relecture(_ montant: Montant?) -> Bool { (montant ?? .zero) > seuilRelecture }

    public static func sansFacture(_ montant: Montant?, piece: Geste.Piece = .facture, collaborateur: String) -> [Alerte] {
        [
            Alerte(genre: .perte, texte: Textes.Alertes.tva),
            Alerte(genre: .perte, texte: Textes.Alertes.controle),
            relecture(montant) ? Alerte(genre: .perte, texte: Textes.Alertes.relecture(collaborateur))
                : Alerte(genre: .rattrapage, texte: Textes.Alertes.siRetrouve(piece)),
        ]
    }

    /// Un relevé qui ne viendra pas : une seule phrase, elle dit tout.
    public static func sansTicketZ(_ texte: String) -> Alerte { Alerte(genre: .perte, texte: texte) }

    /// Fermer son accès pendant que des papiers attendent le réseau.
    public static func fermer(enAttente n: Int) -> [Alerte] { [Alerte(genre: .perte, texte: Textes.Compte.fermerAttente(n))] }

    /// Reprendre les chiffres de l'an dernier : le stock d'abord, c'est lui qui change le bénéfice.
    public static func chiffres(stock: Bool, caisse: Bool, collaborateur: String) -> [Alerte] {
        (stock ? [Alerte(genre: .perte, texte: Textes.Alertes.stock(collaborateur))] : [])
            + (caisse ? [Alerte(genre: .perte, texte: Textes.Alertes.caisse(collaborateur))] : [])
    }
}
