import Foundation
import Noyau
import SwiftUI

// Où on peut être dans l'application. Un lieu ne porte que des identifiants : les données restent dans `Espace`.

public enum Onglet: Hashable, Sendable, CaseIterable {
    case factures, documents, questions
}

/// Les deux moitiés de la première rubrique.
enum Volet: Hashable {
    case aEnvoyer, dejaLa
}

/// Une page ouverte par-dessus une rubrique. Elle glisse depuis la droite, et repart d'un balayage.
enum Page: Hashable {
    case fournisseur(Fournisseur.ID)
    case sansVous
    case annee
    case geste(Geste.ID)
    case rayon(Rayon.ID)
}

/// Un panneau monté du bas. La rubrique reste dessous, assombrie.
enum Panneau: Hashable {
    case sansPapier(Paiement.ID)
    case autrement(Prise.But)
    case rappel
    case espace
    case fermerAcces
}

/// Ce qui est sous la lampe du robot : la feuille blanche a glissé, il ne reste que lui et le papier.
enum Lampe: Hashable {
    case prise
    case papier(Papier.ID)
    case document(DocumentClient.ID)
    case courrier(Message.ID)
    case fichier(Geste.ID)
}

/// Entrer dans l'application.
public enum Porte: Hashable, Sendable {
    case mail
    case code(String)
    /// La carte de la personne : « C'est bien vous ? »
    case confirmer
    case ouverte
    case fermee
    case miseAJour
}

/// Une photo en train de se prendre.
struct Prise: Hashable {
    enum But: Hashable {
        /// Le mois : une ligne précise, ou n'importe quel papier.
        case papier(Paiement.ID?)
        /// Un papier de l'année.
        case geste(Geste.ID)
        case courrier
        case stock
    }

    enum Etape: Hashable {
        case vise, net, lit
        case lus([Papier.ID])
        /// C'est le ticket du terminal de carte. `force` : l'avertissement est affiché.
        case carte(Lecture, force: Bool)
        /// Plusieurs paiements possibles.
        case doute(Lecture, [Paiement.ID])
        case inconnu(Lecture)
        /// Le bon papier, mais celui d'un autre mois.
        case autreMois(Lecture, Paiement.ID)
        /// Le bon mois, mais un morceau seulement : le ticket Z d'un soir, un relevé de quinzaine.
        case partiel(Lecture, Paiement.ID)
        /// La facture d'un geste de l'année.
        case bonne(Lecture)
        /// Gardés sur l'iPhone : ils partiront tout seuls.
        case garde(Int)
        case deja
        case refus(Envoi.Refus)
        /// L'appareil photo est coupé dans les réglages.
        case coupe
    }

    /// Une nouvelle prise remplace la précédente : ce qui arrive pour l'ancienne ne s'affiche plus.
    let id = UUID()
    var but: But
    var plusieurs = false
    var etape = Etape.vise
    /// Combien de papiers sont nets dans le viseur.
    var vus = 0
    /// Ce qui a été pris. Vide tant qu'il vise.
    var sujet: Sujet?
    /// Combien, dans un lot, sont à refaire.
    var refaire = 0
    /// Photographié, ou choisi dans les fichiers de l'iPhone : le suivant se prend de la même façon.
    var origine = Papier.Origine.photo
}
