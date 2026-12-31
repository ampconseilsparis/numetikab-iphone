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
        let mots = recherche.simplifie.split(separator: " ").map(String.init)
        guard !mots.isEmpty else { return achats }
        return achats.filter { a in
            let ou = [a.nom, a.montant?.complet ?? "", a.jour?.long ?? ""].joined(separator: " ").simplifie.replacing("\u{202f}", with: " ").replacing("\u{a0}", with: " ")
            let colle = ou.replacing(" ", with: "")
            return mots.allSatisfy { ou.contains($0) || colle.contains($0) }
        }
    }

    /// Un trait chacun : tout ce que le cabinet a demandé, et ce qui est arrivé en plus le même mois. Il demande parfois un mois plus ancien.
    var achatsDuMois: [Achat] {
        guard let m = mois else { return achats }
        let demandes = m.fournisseurs.filter(\.nature.estAchat).flatMap(\.paiements), ids = Set(demandes.map(\.id))
        let la = demandes.compactMap(\.jour).max() ?? Jour(annee: m.annee, mois: m.mois, jour: 1)
        return achats.filter { a in
            guard !ids.contains(a.id), let jour = a.jour, let la else { return true }
            return jour.memeMois(la)
        }
    }
}
