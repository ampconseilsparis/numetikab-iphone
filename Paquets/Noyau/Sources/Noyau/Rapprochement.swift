/// Le paiement qui va avec un papier.
public enum Rapprochement: Hashable, Sendable {
    /// Le même montant au centime, et rien d'autre n'y ressemble : le client n'a rien à confirmer.
    case sur(Paiement.ID)
    /// Plusieurs paiements possibles, ou un doute : le client montre le bon.
    case aConfirmer([Paiement.ID])
    /// Le bon papier, mais celui d'un autre mois.
    case autreMois([Paiement.ID])
    /// Le bon mois, mais un morceau seulement : le ticket Z d'un soir, un relevé de quinzaine.
    case partiel(Paiement.ID)
    /// Rien dans la liste. Le papier est gardé quand même.
    case inconnu
}

extension Rapprochement {
    /// Une facture est payée le jour même, ou dans les deux mois. Cinq jours d'avance pour un acompte.
    static let delai = -5...62
    /// Au-delà, on ne choisit plus : on cherche.
    static let choix = 4
    /// Un achat par carte sort de la banque dans les trois jours.
    private static let memesJours = 3

    public static func chercher(_ papier: Lecture, dans liste: [Fournisseur]) -> Rapprochement {
        if papier.nature.duMois { return duMois(papier, liste.filter { $0.nature == papier.nature }) }
        if let sorte = papier.sorte {
            let demande = document(papier, sorte, liste.filter { $0.nature == .document })
            if papier.nature == .document || demande != .inconnu { return demande }
        }
        // Un document demandé n'a pas de paiement : une facture ne se range pas dessus.
        let achats = liste.filter(\.nature.estAchat)
        let trouve = achat(papier, achats.flatMap { f in f.manquants.map { (f, $0) } })
        guard trouve == .inconnu else { return trouve }
        // Perdue hier, retrouvée aujourd'hui : il l'avait expliquée, et la voilà.
        return achat(papier, achats.flatMap { f in f.paiements.filter(\.estExplique).map { (f, $0) } })
    }

    /// Le même papier, déjà chez le cabinet et repris en photo : même fournisseur, même jour, même somme, et rien qui les distingue.
    /// Un relevé n'en est pas : deux comptes de la même banque ont le même nom et le même mois.
    public static func deja(_ papier: Lecture, parmi papiers: [Papier], dans liste: [Fournisseur]) -> Bool {
        guard [.facture, .ticket, .devis, .ticketZ].contains(papier.nature), let jour = papier.jour, let montant = papier.montant else { return false }
        let memeMaison = { (nom: String) in papier.nature == .ticketZ || memeNom(nom, papier.fournisseur) }
        guard let connu = papiers.first(where: { p in
            p.nature == papier.nature && p.jour == jour && p.debut == papier.debut && p.montant == montant && memeMaison(p.fournisseur) && !p.aReprendre
                && memeNumero(p.numero, papier.numero) && (p.tva == nil || papier.tva == nil || p.tva == papier.tva)
        }) else { return false }
        switch chercher(papier, dans: liste) {
        case .inconnu, .autreMois: return true
        case .sur, .aConfirmer, .partiel:
            // La même somme attend encore. Si ce papier a déjà son paiement, c'est celui d'un autre mois : la facture de novembre ne vaut pas pour décembre.
            // Payé le même jour, c'est un deuxième achat.
            let place = connu.etape == .rapprochee || liste.contains { $0.paiements.contains { $0.etat == .recu(papier: connu.id) } }
            let memeJour = liste.contains { f in
                memeMaison(f.nom) && f.manquants.contains { p in p.montant == montant && p.jour.map { abs($0.depuis(jour)) <= memesJours } != false }
            }
            return place && !memeJour
        }
    }

    /// Un relevé ou un ticket Z : c'est son mois qui le place, et la banque quand son nom se lit.
    private static func duMois(_ papier: Lecture, _ lignes: [Fournisseur]) -> Rapprochement {
        // Un ticket Z porte le nom du client, jamais celui de la caisse.
        let nom = papier.nature == .releve ? papier.fournisseur : nil
        let nommes = lignes.filter { memeNom($0.nom, nom) }, siennes = nommes.isEmpty ? lignes : nommes, ouverts = siennes.flatMap(\.manquants)
        guard let mois = papier.mois else { return choisir(ouverts) }
        // Un morceau de mois rejoint ceux qui sont déjà là.
        let dedans = siennes.flatMap(\.paiements).filter { p in p.jour.map(mois.memeMois) != false && (!papier.couvreUnMois || !(p.estRecu || p.enRoute)) }
        let attendus = dedans.filter { $0.etat == nil }, bons = attendus.isEmpty ? dedans : attendus
        if bons.isEmpty { return ouverts.isEmpty ? .inconnu : .autreMois(Array(ouverts.map(\.id).prefix(choix))) }
        // Une banque qu'on n'attendait pas : le client confirme.
        if nom != nil, nommes.isEmpty { return .aConfirmer(Array(bons.map(\.id).prefix(choix))) }
        if bons.count == 1, !papier.couvreUnMois, !bons[0].estRecu, !bons[0].enRoute { return .partiel(bons[0].id) }
        return choisir(bons)
    }

    /// Un document demandé se reconnaît à ce qu'il est : « Assurance du camion » attend une attestation d'assurance. Entre deux, celui dont le papier dit
    /// les mots : le camion, les locaux. S'ils se valent, c'est le cabinet qui le range : un document à trier vaut mieux qu'un document au mauvais endroit.
    private static func document(_ papier: Lecture, _ sorte: SorteDeDocument, _ lignes: [Fournisseur]) -> Rapprochement {
        func parmi(_ attendus: (Fournisseur) -> Paiement?) -> Rapprochement {
            let bons = lignes.compactMap { f -> (nom: String, p: Paiement.ID, score: Int)? in
                let forts = Set(f.nom.mots.filter { $0.count > 3 }), tus = forts.subtracting(papier.dits)
                guard let p = attendus(f), SorteDeDocument(demande: f.nom) == sorte || (!forts.isEmpty && tus.isEmpty) else { return nil }
                return (f.nom, p.id, forts.subtracting(tus).subtracting(sorte.communs).count - tus.subtracting(sorte.communs).count)
            }
            guard let mieux = bons.map(\.score).max() else { return .inconnu }
            let premiers = bons.filter { $0.score == mieux }
            return Set(premiers.map(\.nom)).count == 1 ? .sur(premiers[0].p) : .inconnu
        }
        let trouve = parmi { $0.manquants.first }
        return trouve == .inconnu ? parmi { $0.paiements.first(where: \.estExplique) } : trouve
    }

    private static func choisir(_ p: [Paiement]) -> Rapprochement {
        p.count == 1 ? .sur(p[0].id) : p.isEmpty ? .inconnu : .aConfirmer(Array(p.map(\.id).prefix(choix)))
    }

    /// Une facture, un ticket : c'est la somme qui le place, puis la date et le nom.
    private static func achat(_ papier: Lecture, _ ouverts: [(Fournisseur, Paiement)]) -> Rapprochement {
        guard let montant = papier.montant else {
            // Le total ne se lit pas, mais on sait chez qui : le client montre lequel, parmi ceux payés dans les temps s'il y en a.
            let siens = ouverts.filter { memeNom($0.0.nom, papier.fournisseur) }.map { $0.1 }
            let possibles = siens.filter { tombe(papier.jour, $0.jour) != false }
            return siens.isEmpty ? .inconnu : .aConfirmer(proches(possibles.isEmpty ? siens : possibles, papier.jour))
        }
        let memeSomme = ouverts.filter { $0.1.montant == montant }
        let nommes = memeSomme.filter { memeNom($0.0.nom, papier.fournisseur) }
        let restants = nommes.isEmpty ? memeSomme : nommes
        // C'est la somme d'un autre, et le nom de celui-ci est dans la liste : on ne range pas chez l'autre sans demander.
        if nommes.isEmpty, !memeSomme.isEmpty, ouverts.contains(where: { memeNom($0.0.nom, papier.fournisseur) }) {
            return .aConfirmer(proches(memeSomme.map { $0.1 }, papier.jour))
        }
        /// Sous un autre nom, la somme et le jour doivent aller ensemble : sinon ce n'est peut-être qu'un hasard.
        func seul(_ p: Paiement) -> Rapprochement {
            guard nommes.isEmpty, papier.fournisseur != nil, let paye = p.jour, let du = papier.jour else { return .sur(p.id) }
            return abs(paye.depuis(du)) <= memesJours ? .sur(p.id) : .aConfirmer([p.id])
        }

        if restants.count == 1 {
            // Un loyer, un abonnement : la même somme revient chaque mois. Une date d'un autre mois se vérifie.
            let p = restants[0].1, dansLesTemps = tombe(papier.jour, p.jour)
            return dansLesTemps == true || (dansLesTemps == nil && !nommes.isEmpty) ? seul(p) : .aConfirmer([p.id])
        }
        if restants.count > 1 {
            let siens = restants.map { $0.1 }, duJour = siens.filter { $0.jour != nil && $0.jour == papier.jour }
            if duJour.count == 1 { return .sur(duJour[0].id) }
            guard let du = papier.jour else { return .aConfirmer(proches(siens, nil)) }
            // Un seul a été payé après le papier, et dans les temps.
            let apres = siens.filter { p in p.jour.map { $0 >= du } == true && tombe(du, p.jour) == true }.sorted(by: avant)
            if apres.count == 1 { return seul(apres[0]) }
            // Un abonnement : payé dans les dix jours, et le suivant ne vient qu'un mois plus tard.
            if !nommes.isEmpty, apres.count > 1, let un = apres[0].jour, let deux = apres[1].jour, un.depuis(du) <= 10, deux.depuis(un) >= 20 {
                return .sur(apres[0].id)
            }
            return .aConfirmer(proches(siens, du))
        }

        // Un pourboire, un avoir, un règlement en deux fois : même fournisseur, même jour, montant voisin.
        let voisins = ouverts.filter { f, p in
            guard let jour = p.jour, let du = papier.jour, let paye = p.montant, memeNom(f.nom, papier.fournisseur) else { return false }
            return abs(jour.depuis(du)) <= memesJours && abs(paye.centimes - montant.centimes) * 10 <= montant.centimes
        }
        return voisins.isEmpty ? .inconnu : .aConfirmer(proches(voisins.map { $0.1 }, papier.jour))
    }

    /// Payé dans les temps ? Vide quand une des deux dates manque.
    private static func tombe(_ papier: Jour?, _ paiement: Jour?) -> Bool? {
        guard let papier, let paiement else { return nil }
        return delai.contains(paiement.depuis(papier))
    }

    private static func avant(_ a: Paiement, _ b: Paiement) -> Bool { (a.jour?.rang ?? 0) < (b.jour?.rang ?? 0) }

    /// Les plus proches de la date du papier, ou les plus récents s'il n'en a pas, dans l'ordre des jours.
    private static func proches(_ liste: [Paiement], _ jour: Jour?) -> [Paiement.ID] {
        guard liste.count > choix else { return liste.map(\.id) }
        let p = liste.sorted(by: avant)
        guard let jour else { return p.suffix(choix).map(\.id) }
        let ecarts: [Int] = p.map { q in q.jour.map { abs($0.depuis(jour)) } ?? .max }
        let gardes = Set(p.indices.sorted { (ecarts[$0], $0) < (ecarts[$1], $1) }.prefix(choix))
        return p.indices.filter(gardes.contains).map { p[$0].id }
    }

    /// « GC-2611-084 » et « 2611 084 » se valent. Deux numéros qui se contredisent, ce sont deux factures.
    private static func memeNumero(_ a: String?, _ b: String?) -> Bool {
        let x = (a ?? "").mots.joined(), y = (b ?? "").mots.joined()
        return x.isEmpty || y.isEmpty || x.hasSuffix(y) || y.hasSuffix(x)
    }

    private static func memeNom(_ a: String, _ b: String?) -> Bool {
        guard let b else { return false }
        let (x, y) = (Set(Regroupement.clef(a).split(separator: " ")), Set(Regroupement.clef(b).split(separator: " ")))
        return !x.isEmpty && !y.isEmpty && (x.isSubset(of: y) || y.isSubset(of: x))
    }
}
