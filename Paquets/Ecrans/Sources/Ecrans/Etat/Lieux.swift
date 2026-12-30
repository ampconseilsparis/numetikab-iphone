import Foundation
import Noyau
import SwiftUI

// Où on peut être dans l'application. Un lieu ne porte que des identifiants : les données restent dans `Espace`.

public enum Onglet: Hashable, Sendable, CaseIterable {
    case factures, argent, documents, equipe, questions
}

/// Une page ouverte par-dessus une rubrique. Elle glisse depuis la droite, et repart d'un balayage.
enum Page: Hashable {
    case fournisseur(Fournisseur.ID)
    case dejaLa
    case sansVous
    case annee
    case geste(Geste.ID)
    case rayon(Rayon.ID)
    // Argent
    case etSi, votreMois, facture, avances
    // Équipe
    case salarie(Salarie.ID), bulletins, embauche
    /// Les papiers qu'on lui demande.
    case lot(Lot.ID)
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
    /// Le vrai fichier d'un papier, en entier.
    case original(Papier.ID)
    case courrier(Message.ID)
    case fichier(Geste.ID)
    /// La facture qu'il vient de faire.
    case facture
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
        /// Des photos sont prises, et pas encore envoyées : il dit ce qu'il en fait.
        case enMain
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
    }

    /// Une nouvelle prise remplace la précédente : ce qui arrive pour l'ancienne ne s'affiche plus.
    var id = UUID()
    var but: But
    /// Toutes les photos, dans l'ordre. Tout part à la fin.
    var pile: [Photo] = []
    /// Ce qu'il a touché pour la prochaine photo : « Page 2 », ou « Autre facture ». Vide : le robot le devine.
    var suite: Bool?
    /// Il l'a dit : il a un ticket Z par soir, pas un pour le mois.
    var parJour = false
    var etape = Etape.vise
    /// Combien de papiers sont nets dans le viseur.
    var vus = 0
    /// Le papier ne bouge plus : l'anneau se remplit, et la photo va partir toute seule.
    var compte = false
    /// Ce qui a été pris. Vide tant qu'il vise.
    var sujet: Sujet?
    /// Combien sont à refaire : floues, ou refusées.
    var refaire = 0
    /// Photographié, ou choisi dans les fichiers de l'iPhone : le suivant se prend de la même façon.
    var origine = Papier.Origine.photo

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
}
