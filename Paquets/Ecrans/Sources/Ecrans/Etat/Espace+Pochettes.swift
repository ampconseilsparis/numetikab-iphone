import Foundation
import Noyau

/// Ce que les pochettes ouvertes demandent souvent.
extension Espace {
    /// Où en est un papier, en quelques mots. Vide s'il manque encore.
    func suite(_ etat: EtatPaiement?, _ nature: Nature, de paiement: Paiement.ID) -> String? {
        switch etat {
        case nil: return nil
        case .recu(let id):
            if let ou = retrouves[paiement] { return Textes.Factures.retrouvee(nature, ou) }
            guard let quand = papier(id)?.suivi.first?.quand else { return Textes.Accueil.recu(nature) }
            return Textes.Factures.recue(nature, Textes.Envoi.quand(quand, aujourdhui: aujourdhui))
        case .attend: return reseau ? Textes.Accueil.enRoute(nature) : Textes.Factures.partira(nature)
        case .explique: return Textes.Accueil.vousNeLavezPas
        }
    }

    /// Le relevé est obligatoire, et s'en passer se décide par la personne qui dirige.
    func peutDireNon(_ nature: Nature) -> Bool { voitTout && !Motif.proposes(pour: nature).isEmpty }

    /// Parmi ces achats, ceux que cherche le client : un nom, un montant, une date.
    func trouves(_ achats: [Achat]) -> [Achat] {
        let mots = motsCherches
        guard !mots.isEmpty else { return achats }
        return achats.filter { Self.repond(mots, [$0.nom, $0.montant?.complet ?? "", $0.jour?.long ?? ""]) }
    }

    /// Ce qu'il a écrit dans la recherche, mot par mot.
    var motsCherches: [String] { recherche.simplifie.split(separator: " ").map(String.init) }

    /// Tous ses mots y sont. « 1240 » trouve aussi « 1 240 € ».
    static func repond(_ mots: [String], _ ou: [String]) -> Bool {
        let texte = ou.joined(separator: " ").simplifie.replacing("\u{202f}", with: " ").replacing("\u{a0}", with: " ")
        let colle = texte.replacing(" ", with: "")
        return mots.allSatisfy { texte.contains($0) || colle.contains($0) }
    }

    /// Un trait chacun : tout ce que le cabinet a demandé, et ce qui est arrivé en plus le même mois. Il demande parfois un mois plus ancien.
    var achatsAttendus: [Achat] { attendus(achats) }

    func attendus(_ achats: [Achat]) -> [Achat] {
        guard let m = mois else { return achats }
        let la = m.fournisseurs.filter(\.nature.estAchat).flatMap(\.paiements).compactMap(\.jour).max() ?? Jour(annee: m.annee, mois: m.mois, jour: 1)
        return achats.filter { a in
            // Un paiement demandé a son fournisseur, du mois ou de l'année.
            guard a.chez.isEmpty, let jour = a.jour, let la else { return true }
            return jour.memeMois(la)
        }
    }
}
