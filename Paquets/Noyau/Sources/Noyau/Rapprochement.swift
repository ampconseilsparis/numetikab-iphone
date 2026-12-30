/// Le paiement qui va avec un papier.
public enum Rapprochement: Hashable, Sendable {
    /// Le même montant au centime, et rien d'autre n'y ressemble : le client n'a rien à confirmer.
    case sur(Paiement.ID)
    /// Plusieurs paiements possibles, ou un doute : le client montre le bon.
    case aConfirmer([Paiement.ID])
    /// Rien dans la liste. Le papier est gardé quand même.
    case inconnu
}

extension Rapprochement {
    /// Une facture est payée le jour même, ou dans les deux mois. Cinq jours d'avance pour un acompte.
    static let delai = -5...62

    public static func chercher(_ papier: Lecture, dans liste: [Fournisseur]) -> Rapprochement {
        if papier.nature == .releve {
            let releves = liste.filter { $0.nature == .releve }.flatMap { f in f.manquants.map { (f, $0) } }
            let nommes = releves.filter { memeNom($0.0.nom, papier.fournisseur) }
            if let seul = nommes.count == 1 ? nommes.first : releves.count == 1 ? releves.first : nil { return .sur(seul.1.id) }
            return releves.isEmpty ? .inconnu : .aConfirmer(releves.map { $0.1.id })
        }

        let ouverts = liste.filter { $0.nature != .releve }.flatMap { f in f.manquants.map { (f, $0) } }
        guard let montant = papier.montant else { return .inconnu }
        let memeSomme = ouverts.filter { $0.1.montant == montant }

        if let seul = memeSomme.first, memeSomme.count == 1 {
            return memeNom(seul.0.nom, papier.fournisseur) || tombe(papier.jour, seul.1.jour) ? .sur(seul.1.id) : .aConfirmer([seul.1.id])
        }
        if memeSomme.count > 1 {
            let nommes = memeSomme.filter { memeNom($0.0.nom, papier.fournisseur) }
            let restants = nommes.isEmpty ? memeSomme : nommes
            if restants.count == 1 { return .sur(restants[0].1.id) }
            let duJour = restants.filter { $0.1.jour != nil && $0.1.jour == papier.jour }
            return duJour.count == 1 ? .sur(duJour[0].1.id) : .aConfirmer(restants.map { $0.1.id })
        }

        // Un pourboire, un avoir, un règlement en deux fois : même fournisseur, même jour, montant voisin.
        let voisins = ouverts.filter { f, p in
            guard let jour = p.jour, let du = papier.jour, let paye = p.montant, memeNom(f.nom, papier.fournisseur) else { return false }
            return abs(jour.depuis(du)) <= 3 && abs(paye.centimes - montant.centimes) * 10 <= montant.centimes
        }
        return voisins.isEmpty ? .inconnu : .aConfirmer(voisins.map { $0.1.id })
    }

    private static func tombe(_ papier: Jour?, _ paiement: Jour?) -> Bool {
        guard let papier, let paiement else { return false }
        return delai.contains(paiement.depuis(papier))
    }

    private static func memeNom(_ a: String, _ b: String?) -> Bool {
        guard let b else { return false }
        let (x, y) = (Set(Regroupement.clef(a).split(separator: " ")), Set(Regroupement.clef(b).split(separator: " ")))
        return !x.isEmpty && !y.isEmpty && (x.isSubset(of: y) || y.isSubset(of: x))
    }
}
