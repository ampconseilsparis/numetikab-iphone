import UIKit

/// Les dessins de l'iPhone dont l'application se sert. Un nom qui n'existe pas ne montrerait rien : `inconnues` le dit.
enum Icone: String, CaseIterable {
    case fermer = "xmark"
    case personne = "person.crop.circle"
    case photo = "viewfinder"
    case documents = "folder"
    case equipe = "person.2"
    case retour = "chevron.left"
    case suite = "chevron.right"
    case coche = "checkmark"
    case croix = "multiply"
    case attention = "exclamationmark.triangle"
    case chercher = "magnifyingglass"
    case effacer = "xmark.circle.fill"
    case mail = "envelope"
    case fichier = "doc"
    case calcul = "plus.forwardslash.minus"
    case attente = "clock"
    case mesPhotos = "photo"
    case partager = "square.and.arrow.up"
    case envoyer = "arrow.up"
    case visage = "faceid"
    case doigt = "touchid"
    case nuage = "wifi.slash"
    case cloche = "bell"
    case sansVous = "tray.and.arrow.down"
    case question = "questionmark.circle"
    case cadenas = "lock"
    case sortie = "rectangle.portrait.and.arrow.right"
    case societe = "building.2"
    case courrier = "doc.text.viewfinder"
    case bas = "chevron.down"
    case banque = "building.columns"
    case achats = "doc.text"
    case parler = "bubble.left"
    case camera = "camera"
    case crayon = "pencil"

    /// Celles que cet iPhone ne connaît pas.
    static var inconnues: [String] { (allCases.map(\.rawValue) + Genre.allCases.compactMap(\.icone)).filter { UIImage(systemName: $0) == nil } }
}
