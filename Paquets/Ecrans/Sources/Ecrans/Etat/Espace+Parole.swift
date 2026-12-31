import Noyau
import Robot
import SwiftUI

/// Ce que dit le robot, la tête qu'il fait et ce que montre sa rampe : tout se déduit de l'endroit où on est.
extension Espace {
    var parole: Parole { mot ?? paroleDuLieu }

    private var paroleDuLieu: Parole {
        guard porte == .ouverte else { return paroleDeLaPorte }
        if let lampe { return parole(sous: lampe) }
        if etat == .ouvre { return Paroles.ouvre }
        if etat == .panne { return Paroles.panne }
        if let panneau { return parole(sur: panneau) }
        if let page { return parole(de: page) }
        return paroleDeLaRubrique
    }

    private var paroleDeLaPorte: Parole {
        switch porte {
        case .mail: Paroles.bienvenue
        case .code:
            switch refus {
            case .mauvaisCode(let reste): Paroles.codeFaux(reste: reste)
            case .codePerime: Paroles.codePerime
            case .tropDEssais: Paroles.essaisFinis
            case .sansCode: Paroles.sansCode
            case .horsLigne: Paroles.pasParti
            case nil: Paroles.codeParti
            }
        case .confirmer: occupe ? Paroles.ouvre : Paroles.cEstVous
        case .fermee: Paroles.ferme()
        case .miseAJour: Paroles.miseAJour
        case .ouverte: Paroles.ouvre
        }
    }

    private var paroleDeLaRubrique: Parole {
        switch onglet {
        case .factures:
            if !reseau { return Paroles.sansReseau(attendent) }
            // Rien ce mois-ci : c'est l'année à finir qu'il dit, s'il y en a une.
            guard let mois, !mois.vide else { return paroleDeLAnnee ?? Paroles.vide(prenom) }
            return Paroles.mois(mois, prenom: prenom)
        case .argent:
            return argent.map { Paroles.aVous($0, aujourdhui) } ?? Paroles.argentVide
        case .equipe:
            return equipe.map(Paroles.equipe) ?? Paroles.equipeVide
        case .documents:
            if !voitTout { return Paroles.reserve }
            return documents.documents.isEmpty ? Paroles.documentsVides(collaborateur) : Paroles.prets
        case .questions:
            return attendReponse ? Paroles.regarde(collaborateur) : Paroles.questions(collaborateur)
        }
    }

    private var paroleDeLAnnee: Parole? {
        bilan.map { Paroles.bilan($0, collaborateur: collaborateur, aujourdhui: aujourdhui, seul: arriveSeul) }
    }

    private func parole(de page: Page) -> Parole {
        switch page {
        case .fournisseur(let id):
            return fournisseur(id).map(Paroles.fournisseur) ?? Paroles.merci
        case .dejaLa:
            return papiers.isEmpty ? Paroles.vide(prenom) : Paroles.toutEstIci
        case .sansVous:
            guard let mois else { return Paroles.merci }
            return Paroles.sansVous(mois.sansVous, mois: mois.mois, encore: mois.encoreAPrendre, aPrendre: mois.aPrendre)
        case .annee:
            return paroleDeLAnnee ?? Paroles.merci
        case .geste(let id):
            guard let g = geste(id) else { return Paroles.merci }
            if g.genre == .chiffres, g.etat == nil { return paroleDesChiffres }
            return force == id ? Paroles.sansFacture : Paroles.geste(g)
        case .rayon: return Paroles.rayon
        case .etSi:
            return argent.map { Paroles.idee(Prevision($0, aujourdhui: aujourdhui, avec: idee)) } ?? Paroles.argentVide
        case .votreMois: return argent?.bilanDuMois.map(Paroles.leMois) ?? Paroles.argentVide
        case .facture: return Paroles.nouvelleFacture
        case .avances: return Paroles.avances(argent?.du ?? .zero)
        case .salarie(let id): return salarie(id).map(Paroles.salarie) ?? Paroles.equipeVide
        case .bulletins: return Paroles.bulletins
        case .embauche: return Paroles.embauche(embauche.net)
        case .lot(let id): return lot(id).map(Paroles.lot) ?? Paroles.prets
        }
    }

    private var paroleDesChiffres: Parole {
        if force != nil { return Paroles.anDernier }
        return champ == .caisse ? Paroles.caisse(caisse) : Paroles.stock(stock, le: bilan?.dernierJour)
    }

    private func parole(sur panneau: Panneau) -> Parole {
        switch panneau {
        case .sansPapier: cherche ? Paroles.cherche : Paroles.pasGrave
        case .autrement: Paroles.autrement
        case .rappel: Paroles.rappel
        case .espace: Paroles.compte(prenom)
        case .fermerAcces: Paroles.avantDeFermer
        }
    }

    private func parole(sous lampe: Lampe) -> Parole {
        switch lampe {
        case .prise: return paroleDeLaPrise
        case .papier(let id): return papier(id).map(Paroles.papier) ?? Paroles.merci
        case .document(let id):
            guard let d = documents.documents.first(where: { $0.id == id }) else { return Paroles.prets }
            return d.fichier == true ? parole(original: .document(id), d.dit) : d.dit
        case .original(let id): return parole(original: .papier(id), Paroles.original)
        case .courrier(let id): return messages.first { $0.id == id }?.courrier?.dit ?? Paroles.trouveReponse
        case .facture: return facturePrete.map { Paroles.facturePrete($0.montant, collaborateur) } ?? Paroles.nouvelleFacture
        case .signature(let id):
            if signature(id)?.signeLe != nil { return Paroles.signe }
            guard let l = lettres[id], l.fichier != nil || l.ratee else { return Paroles.ouvreLettre }
            if l.ratee { return Paroles.lettreFermee }
            if signe { return Paroles.signez }
            return l.lue ? Paroles.toutVu : Paroles.lisez
        case .fichier(let id):
            guard let lecture else { return Paroles.jePrendsLeFichier }
            guard lecture.finie else { return Paroles.litTout }
            if let g = geste(id), g.etat != .recu, g.aTrouver > 0 { return Paroles.encore(g.aTrouver) }
            return lecture.fichier.nouvelles > 0 ? Paroles.toutLu(lecture.fichier.nouvelles) : Paroles.dejaRecue
        }
    }

    /// Le vrai fichier s'ouvre, ou ne s'ouvre pas. `la` : ce qu'il en dit une fois ouvert.
    private func parole(original p: PieceRangee, _ la: Parole) -> Parole {
        switch originaux[p] {
        case nil: Paroles.ouvreOriginal
        case .la?: la
        case .ratee?: Paroles.originalFerme
        case .absent?: Paroles.sansOriginal
        }
    }

    private var paroleDeLaPrise: Parole {
        if case .lus(let ids) = prise.etape, prise.refaire > 0 { return Paroles.presque(ids.count) }
        switch prise.etape {
        case .vise, .net, .prend, .lit: return paroleDuViseur
        case .enMain: return Paroles.enMain(prise.papiers)
        case .lus(let ids):
            let lus = ids.compactMap(papier)
            if lus.count == 1, !aSaPlace(lus[0]) { return Paroles.papier(lus[0]) }
            return Paroles.lus(lus)
        case .carte(_, let force): return force ? Paroles.mefiance : Paroles.ticketCarte
        case .doute(let l, let choix): return Paroles.laquelle(choix.count, l.nature)
        case .autreMois(let l, let p): return Paroles.autreMois(lu: l.mois, voulu: fournisseur(de: p)?.1.jour)
        case .partiel(let l, _): return Paroles.partiel(l)
        case .inconnu: return Paroles.inconnu
        case .bonne(let l): return parole(recu: l.nature)
        case .garde(let n): return Paroles.garde(n, reseau: reseau)
        case .deja: return Paroles.dejaRecue
        case .refus(let r): return Paroles.refuse(r)
        case .coupe: return Paroles.camera
        }
    }

    private var paroleDuViseur: Parole {
        let nature = natureVisee, floue = prise.refaire > 0, tas = prise.tas, pages = tas.last?.count ?? 0
        if prise.etape == .lit { return tas.count == 1 && pages > 1 ? Paroles.reunies(pages, nature) : Paroles.viseur(.lit, nature: nature) }
        if prise.etape == .net {
            if prise.vus > 1 { return Paroles.vois(prise.vus, seul: prise.compte) }
            // Une fois la première prise, il dit plutôt ce qu'il vient de lire.
            if tas.isEmpty, !floue { return prise.compte ? Paroles.jePrends(nature) : Paroles.viseur(.net, nature: nature) }
        }
        if tas.isEmpty, !floue { return Paroles.viseur(.vise, nature: nature) }
        if let suite = prise.suite, !floue { return Paroles.montrez(page: suite ? pageSuivante : nil) }
        // Un document se prend page après page, jusqu'à ce qu'il dise « Envoyer ».
        if floue ? laSuite : (pages > 1 || reste.attend || nature == .document) { return Paroles.pages(reste, prises: pages, lit: enLecture, floue: floue) }
        return Paroles.rafale(prise.pile.last?.cliches.last?.lecture, nature: nature, floue: floue)
    }

    private func parole(recu nature: Nature) -> Parole {
        if let g = gesteVise, !g.suffitDUn, g.aTrouver > 0 { return Paroles.encore(g.aTrouver) }
        return switch nature {
        case .ticketCarte: Paroles.pris(collaborateur)
        case .courrier: Paroles.jeLis
        default: nature.estFeminin ? Paroles.bonne : Paroles.merci
        }
    }

    /// Son paiement est retrouvé. Sinon, le robot dit seulement qu'il s'en occupe.
    private func aSaPlace(_ p: Papier) -> Bool { p.nature.duMois || p.reglement != nil }

    /// Ce que le client s'apprête à poser devant l'appareil : « Posez-la », « Posez-le ».
    var natureVisee: Nature {
        switch prise.but {
        case .papier(let p?): fournisseur(de: p)?.0.nature ?? .facture
        case .papier(nil): .facture
        case .geste: gesteVise.map { $0.piece == .releve || $0.piece == .echeancier } == true ? .releve : .facture
        case .courrier, .stock: .courrier
        }
    }

    // MARK: L'antenne et la rampe

    /// Jaune : il reste quelque chose à faire ici.
    var antenne: Tete.Antenne {
        guard porte == .ouverte, etat == .pret else { return .verte }
        if let lampe {
            guard lampe == .prise else { return .verte }
            return switch prise.etape {
            case .vise, .enMain, .carte, .doute, .inconnu, .autreMois, .partiel, .refus, .coupe: .jaune
            case .lus, .bonne: prise.refaire > 0 ? .jaune : .verte
            case .net, .prend, .lit, .garde, .deja: .verte
            }
        }
        switch page {
        case .fournisseur(let id): return fournisseur(id)?.manquants.isEmpty == false ? .jaune : .verte
        case .dejaLa, .sansVous, .rayon, .votreMois, .facture, .avances, .salarie, .bulletins, .embauche, .lot: return .verte
        case .etSi: return argent.map { Prevision($0, aujourdhui: aujourdhui, avec: idee).auPlusBas.solde < .zero } == true ? .jaune : .verte
        case .annee: return bilan?.fini == false ? .jaune : .verte
        case .geste(let id):
            let etat = geste(id)?.etat
            return etat == .recu || etat == .attend || etat == .lecture ? .verte : .jaune
        case nil: break
        }
        guard onglet == .factures, let mois else { return .verte }
        return mois.reste > 0 || mois.questionOuverte ? .jaune : .verte
    }

    /// La rampe du mois. Elle s'efface quand on parle de l'année ou des documents.
    var rampe: Rampe? {
        guard porte == .ouverte, etat == .pret else { return nil }
        // Ce qu'il a déjà lu de la lettre.
        if case .signature(let id) = lampe { return lettres[id].flatMap { $0.pages > 0 ? Rampe(lues: $0.dejaVues, sur: $0.pages) : nil } }
        // Ce qui est promis et ce qui est à vous. Une photo prise d'ici ne parle plus du compte.
        if onglet == .argent, lampe != .prise { return argent.map { Rampe($0, aujourdhui: aujourdhui) } }
        guard onglet == .factures, let mois else { return nil }
        switch page {
        case .annee, .geste: return nil
        case .sansVous where mois.sansVousBientot > mois.sansVous: return Rampe(promesse: mois, mois: moisProchain)
        default: break
        }
        if lampe == .prise, case .geste = prise.but { return nil }
        return Rampe(mois, neufs: neufs)
    }

    var moisProchain: Int { aujourdhui.mois % 12 + 1 }

    /// Combien de papiers manquent, sur la pastille de la rubrique.
    var pastille: Int { mois?.reste ?? 0 }
}
