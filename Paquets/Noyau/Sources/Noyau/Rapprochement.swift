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
    /// Au-delà, on ne choisit plus : on cherche.
    static let choix = 4

    public static func chercher(_ papier: Lecture, dans liste: [Fournisseur]) -> Rapprochement {
        if papier.nature == .releve {
            let releves = liste.filter { $0.nature == .releve }.flatMap { f in f.manquants.map { (f, $0) } }
            let nommes = releves.filter { memeNom($0.0.nom, papier.fournisseur) }
            if let seul = nommes.count == 1 ? nommes.first : releves.count == 1 ? releves.first : nil { return .sur(seul.1.id) }
            return releves.isEmpty ? .inconnu : .aConfirmer(releves.map { $0.1.id })
        }

        let ouverts = liste.filter { $0.nature != .releve }.flatMap { f in f.manquants.map { (f, $0) } }
        guard let montant = papier.montant else {
            // Le total ne se lit pas, mais on sait chez qui : le client montre lequel.
            let siens = ouverts.filter { memeNom($0.0.nom, papier.fournisseur) }
            return siens.isEmpty ? .inconnu : .aConfirmer(proches(siens.map { $0.1 }, papier.jour))
        }
        let memeSomme = ouverts.filter { $0.1.montant == montant }
        let nommes = memeSomme.filter { memeNom($0.0.nom, papier.fournisseur) }
        let restants = nommes.isEmpty ? memeSomme : nommes

        if let seul = restants.first, restants.count == 1 {
            // Un loyer, un abonnement : la même somme revient chaque mois. Une date d'un autre mois se vérifie.
            let dansLesTemps = tombe(papier.jour, seul.1.jour)
            return dansLesTemps == true || (dansLesTemps == nil && !nommes.isEmpty) ? .sur(seul.1.id) : .aConfirmer([seul.1.id])
        }
        if restants.count > 1 {
            let duJour = restants.filter { $0.1.jour != nil && $0.1.jour == papier.jour }
            if duJour.count == 1 { return .sur(duJour[0].1.id) }
            // Un seul a été payé après le papier, et dans les temps.
            let apres = restants.filter { _, p in
                guard let paye = p.jour, let du = papier.jour else { return false }
                return paye >= du && tombe(du, paye) == true
            }
            return apres.count == 1 ? .sur(apres[0].1.id) : .aConfirmer(proches(restants.map { $0.1 }, papier.jour))
        }

        // Un pourboire, un avoir, un règlement en deux fois : même fournisseur, même jour, montant voisin.
        let voisins = ouverts.filter { f, p in
            guard let jour = p.jour, let du = papier.jour, let paye = p.montant, memeNom(f.nom, papier.fournisseur) else { return false }
            return abs(jour.depuis(du)) <= 3 && abs(paye.centimes - montant.centimes) * 10 <= montant.centimes
        }
        return voisins.isEmpty ? .inconnu : .aConfirmer(proches(voisins.map { $0.1 }, papier.jour))
    }

    /// Payé dans les temps ? Vide quand une des deux dates manque.
    private static func tombe(_ papier: Jour?, _ paiement: Jour?) -> Bool? {
        guard let papier, let paiement else { return nil }
        return delai.contains(paiement.depuis(papier))
    }

    /// Les plus proches de la date du papier, ou les plus récents s'il n'en a pas. Ils restent dans l'ordre de la liste.
    private static func proches(_ p: [Paiement], _ jour: Jour?) -> [Paiement.ID] {
        guard p.count > choix else { return p.map(\.id) }
        guard let jour else { return p.suffix(choix).map(\.id) }
        let ecarts: [Int] = p.map { q in q.jour.map { abs($0.depuis(jour)) } ?? .max }
        let gardes = Set(p.indices.sorted { (ecarts[$0], $0) < (ecarts[$1], $1) }.prefix(choix))
        return p.indices.filter(gardes.contains).map { p[$0].id }
    }

    private static func memeNom(_ a: String, _ b: String?) -> Bool {
        guard let b else { return false }
        let (x, y) = (Set(Regroupement.clef(a).split(separator: " ")), Set(Regroupement.clef(b).split(separator: " ")))
        return !x.isEmpty && !y.isEmpty && (x.isSubset(of: y) || y.isSubset(of: x))
    }
}
