import Foundation
import Noyau
import SwiftUI

// Où on peut être dans l'application. Un lieu ne porte que des identifiants : les données restent dans `Espace`.

/// Ce qui est à l'écran. L'appareil photo est l'accueil : tout y commence, tout y revient.
enum Vue: Hashable {
    case photo
    /// Ce qu'il reste à faire, une carte à la fois.
    case cartes
    case pochette(Pochette)
}

/// Les quatre pochettes du bas. Tout ce que le client donne va dans l'une d'elles.
public enum Pochette: Hashable, Sendable, CaseIterable {
    case releves, achats, documents, cabinet

    init(_ nature: Nature) {
        self = switch nature {
        case .releve, .ticketZ: .releves
        case .document: .documents
        case .courrier: .cabinet
        case .facture, .ticket, .devis, .ticketCarte: .achats
        }
    }
}

/// Une page ouverte dans une pochette. Elle glisse depuis la droite, et repart d'un balayage.
enum Page: Hashable {
    case sansVous
    case annee
    case geste(Geste.ID)
    /// Tout ce qui manque chez un fournisseur : le mois demandé, et le reste de l'année.
    case fournisseur(String)
    case rayon(Rayon.ID)
    // L'équipe
    case equipe, salarie(Salarie.ID), bulletins, embauche
    /// Les papiers qu'on lui demande.
    case lot(Lot.ID)
}

/// Un panneau monté du bas. L'écran reste dessous, assombri.
enum Panneau: Hashable {
    case sansPapier(Paiement.ID)
    case autrement(Prise.But)
    case rappel
    case espace
    case fermerAcces
}

/// Ce qu'il ouvre pour le lire en entier : un papier, un courrier, la lettre de mission.
enum Lampe: Hashable {
    case papier(Papier.ID)
    case document(DocumentClient.ID)
    /// Le vrai fichier d'un papier, en entier.
    case original(Papier.ID)
    case courrier(Message.ID)
    case fichier(Geste.ID)
    case signature(ASigner.ID)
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
    nonisolated enum But: Hashable, Codable {
        /// Le mois : une ligne précise, ou n'importe quel papier.
        case papier(Paiement.ID?)
        /// Un papier de l'année.
        case geste(Geste.ID)
        case courrier
        case stock
    }

    enum Etape: Hashable {
        case vise, net
        /// Le déclic, quand d'autres photos suivent : l'appareil reste ouvert.
        case prend
        case lit
        /// C'est le ticket du terminal de carte. `force` : l'avertissement est affiché.
        case carte(Lecture, force: Bool)
        /// Plusieurs paiements possibles.
        case doute(Lecture, [Paiement.ID])
        /// Le bon papier, mais celui d'un autre mois.
        case autreMois(Lecture, Paiement.ID)
        /// Le bon mois, mais un morceau seulement : le ticket Z d'un soir, un relevé de quinzaine.
        case partiel(Lecture, Paiement.ID)
        case refus(Envoi.Refus)
        /// L'appareil photo est coupé dans les réglages.
        case coupe

        /// Il ne peut pas ranger ce papier tout seul : il pose une question, et l'appareil attend.
        var demande: Bool {
            switch self {
            case .carte, .doute, .autreMois, .partiel, .refus: true
            case .vise, .net, .prend, .lit, .coupe: false
            }
        }
    }

    /// Une photo de la pile.
    struct Photo: Hashable, Identifiable {
        var id = UUID()
        /// Ce qu'on en voit tout de suite.
        var apercu: Cliche
        /// Le papier, ou les papiers côte à côte. Vide tant qu'elle se lit.
        var cliches: [Cliche] = []
        /// La page suivante du même papier. Sinon, un autre papier commence.
        var suite = false
        /// Il l'a dit lui-même : ce qui est écrit dessus n'y change rien.
        var choisie = false
        /// Il en remplace une floue.
        var reprise = false
        /// L'appareil l'a prise tout seul. Ce qui n'a rien d'un papier de comptes ne part pas.
        var seule = false
    }

    /// Une nouvelle prise remplace la précédente : ce qui arrive pour l'ancienne ne s'affiche plus.
    var id = UUID()
    var but: But
    /// Tout un fournisseur : l'appareil reste ouvert tant qu'il lui en manque.
    var chez: String?
    /// L'écran d'où il est venu montrer ce papier : il y retourne dès qu'il est pris.
    var retour: Vue?
    /// Les photos dont le papier n'est pas encore complet, dans l'ordre. Un papier complet part tout seul.
    var pile: [Photo] = []
    /// Celles du papier qui se range en ce moment, ou qui attend une réponse.
    var tenues: [Photo] = []
    /// « C'est tout » : le dernier papier part sans attendre d'autre page.
    var close = false
    /// Une photo vient d'être prise : le même papier, encore devant l'appareil, ne se reprend pas.
    var dejaPris = false
    /// « Page 2 » : la prochaine photo est la suite du dernier papier. Vide : le robot le devine.
    var suite: Bool?
    /// Il l'a dit : il a un ticket Z par soir, pas un pour le mois.
    var parJour = false
    var etape = Etape.vise
    /// Combien de papiers sont nets dans le viseur.
    var vus = 0
    /// Le papier ne bouge plus : l'anneau se remplit, et la photo va partir toute seule.
    var compte = false
    /// Ce n'est pas celui qu'il vient de prendre.
    var nouveau = false
    /// Il sait ce que c'est. Rien : il n'a pas encore lu.
    var reconnus: Bool?
    /// Ce qui a été pris. Vide tant qu'il vise.
    var sujet: Sujet?
    /// Combien sont à refaire : floues, ou refusées.
    var refaire = 0
    /// Photographié, ou choisi dans les fichiers de l'iPhone : le suivant se prend de la même façon.
    var origine = Papier.Origine.photo
    /// Ce qu'il montrait avant d'ouvrir la liste de ses fichiers : s'il la referme, il y revient.
    var avant: But?
    var chezAvant: String?

    /// L'appareil est ouvert, il attend le déclencheur.
    var ouverte: Bool { [.vise, .net, .prend].contains(etape) }

    /// Les photos, papier par papier.
    var tas: [[Photo]] {
        pile.reduce(into: [[Photo]]()) { tas, photo in
            if photo.suite, !tas.isEmpty { tas[tas.count - 1].append(photo) } else { tas.append([photo]) }
        }
    }

    /// Combien de papiers : deux posés côte à côte font une seule photo.
    var papiers: Int { tas.reduce(0) { $0 + max(1, $1[0].cliches.count) } }

    /// Il a pris quelque chose qui n'est pas encore rangé.
    var retient: Bool { !pile.isEmpty || !tenues.isEmpty }
    /// Rien n'est pris, rien ne se lit, aucune question ne se pose : il peut passer à autre chose sans rien perdre.
    var repose: Bool { !retient && [.vise, .net, .coupe].contains(etape) }
}
