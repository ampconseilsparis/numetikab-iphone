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
        if prise.etape.demande { return paroleDeLaQuestion }
        if let page { return parole(de: page) }
        return attendReponse ? Paroles.regarde(collaborateur) : Paroles.questions(collaborateur)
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

    private var paroleDeLAnnee: Parole? {
        bilan.map { Paroles.bilan($0, collaborateur: collaborateur, aujourdhui: aujourdhui, seul: arriveSeul) }
    }

    private func parole(de page: Page) -> Parole {
        switch page {
        case .sansVous:
            guard let mois else { return Paroles.merci }
            return Paroles.sansVous(mois.sansVous, mois: mois.mois, encore: mois.encoreAPrendre, aPrendre: mois.aPrendre)
        case .annee:
            return paroleDeLAnnee ?? Paroles.merci
        case .geste(let id):
            guard let g = geste(id) else { return Paroles.merci }
            if g.genre == .chiffres, g.etat == nil { return paroleDesChiffres }
            return force == id ? Paroles.sansFacture : Paroles.geste(g)
        case .fournisseur(let clef):
            guard let g = chez(clef)?.geste else { return Paroles.merci }
            return force == g.id ? Paroles.sansFacture : Paroles.geste(g)
        case .rayon: return Paroles.rayon
        case .equipe: return equipe.map(Paroles.equipe) ?? Paroles.equipeVide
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
        case .papier(let id): return papier(id).map(Paroles.papier) ?? Paroles.merci
        case .document(let id):
            guard let d = documents.documents.first(where: { $0.id == id }) else { return Paroles.prets }
            return d.fichier == true ? parole(original: .document(id), d.dit) : d.dit
        case .original(let id): return parole(original: .papier(id), Paroles.original)
        case .courrier(let id): return messages.first { $0.id == id }?.courrier?.dit ?? Paroles.trouveReponse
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

    /// Ce papier ne se range pas tout seul : ce qu'il demande.
    private var paroleDeLaQuestion: Parole {
        switch prise.etape {
        case .carte(_, let force): force ? Paroles.mefiance : Paroles.ticketCarte
        case .doute(let l, let choix): Paroles.laquelle(choix.count, l.nature)
        case .autreMois(let l, let p): Paroles.autreMois(lu: l.mois, voulu: fournisseur(de: p)?.1.jour)
        case .partiel(let l, _): Paroles.partiel(l)
        case .refus(let r): Paroles.refuse(r)
        case .vise, .net, .prend, .lit, .coupe: Paroles.merci
        }
    }

    // MARK: L'appareil photo

    /// Les deux lignes en haut de l'appareil photo, et la tête du robot.
    struct EnTete: Hashable {
        var titre: String
        var sous: String
        var visage: Visage

        init(_ titre: String, _ sous: String = "", _ visage: Visage = .yeux()) {
            self.titre = titre
            self.sous = sous
            self.visage = visage
        }
    }

    /// Ce qu'il voit, ce qu'il lit, sinon ce qu'il reste à montrer.
    var enTete: EnTete {
        typealias T = Textes.Accueil
        if let mot { return EnTete(mot.texte, "", mot.visage) }
        if etat == .ouvre { return EnTete(T.ouvre, T.ouvreSous, .page) }
        let nature = natureVisee
        if prise.etape == .lit { return EnTete(prise.vus > 1 ? T.jeLesLis(prise.vus) : prise.origine == .fichier ? T.jeLesLis(1) : T.jeLis(nature), T.ouvre, .lire) }
        if prise.refaire > 0 { return EnTete(T.floue, T.encoreUneFois, .yeux(.bas)) }
        if prise.etape == .net, devantLui != .encoreLui {
            let sous = devantLui == .attendQuIlAppuie ? T.touchez : T.bougezPas
            if prise.vus > 1 { return EnTete(T.jenVois(prise.vus), sous, .yeux(.bas)) }
            if prise.pile.isEmpty { return EnTete(T.jeVois(nature), sous, .yeux(.bas)) }
        }
        if !prise.pile.isEmpty || prise.etape == .prend { return enTeteDeLaPile(nature) }
        switch prise.but {
        case .courrier: return EnTete(T.courrier, T.courrierSous, .yeux(.bas))
        case .stock: return EnTete(T.stock, T.stockSous, .yeux(.bas))
        case .geste: if let g = gesteVise { return EnTete(g.nom, T.montrezCePapier, .yeux(.bas)) }
        case .papier: break
        }
        if vue == .photo, let vise = vises.first, let (f, p) = fournisseur(de: vise) {
            return EnTete(nomDu(f, p), vises.count > 1 ? T.encore(vises.count) : T.montrezCePapier, .yeux(.bas))
        }
        if etat == .panne { return EnTete(T.panne, T.panneSous, .desole) }
        if !reseau { return EnTete(T.sansReseau, T.partiront(attendent), .desole) }
        return enTeteDuMois
    }

    private func enTeteDeLaPile(_ nature: Nature) -> EnTete {
        typealias T = Textes.Accueil
        if enLecture || prise.etape == .prend { return EnTete(T.jeLis(nature), T.suivante, .lire) }
        guard attendSuite else { return EnTete(T.jeLis(nature), T.suivante, .lire) }
        if case .page(let n, let sur) = reste { return EnTete(T.page(n, sur: sur), [.seLit, .partSeul].contains(devantLui) ? T.bougezPas : T.laSuite, .yeux(.bas)) }
        return EnTete(reste == .total && prise.suite == nil ? T.pasDeTotal : T.page(pageSuivante, sur: nil), T.suiteOuFini, .yeux(.bas))
    }

    private var enTeteDuMois: EnTete {
        typealias T = Textes.Accueil
        let n = mois?.reste ?? 0
        if n > 0 {
            // Il en manque aussi plus tôt dans l'année : ce nombre-là ne parle que du mois.
            if (bilan?.aEnvoyer ?? 0) > 0, let quand = mois?.moisDesPapiers { return EnTete(T.ilManque(n), T.pour(quand)) }
            let du = sansFactureDuMois
            return EnTete(T.ilManque(n), du > .zero ? T.sansFacture(du) : n > 1 ? T.unParUn : T.montrezLe)
        }
        if enPreparation { return EnTete(T.bonjour(prenom), T.jePrepare) }
        let cartes = jeu
        guard !cartes.isEmpty else { return EnTete(T.merci(prenom), T.plusRien, .content) }
        var questions = 0, signatures = 0
        for c in cartes {
            switch c.quoi {
            case .question: questions += 1
            case .lettre: signatures += 1
            case .papiers, .heures, .annee: break
            }
        }
        return EnTete(T.toutEstLa, T.resteAFaire(questions: questions, signatures: signatures, autres: cartes.count - questions - signatures), .content)
    }

    /// « Relevé de décembre », « Primeurs Lacroix ».
    func nomDu(_ f: Fournisseur, _ p: Paiement) -> String {
        f.nature.duMois ? Textes.Envoi.duMois(f.nature, (p.jour ?? aujourdhui).mois) : f.nom
    }

    /// Ce que le client s'apprête à poser devant l'appareil : « Je la vois », « Je le vois ».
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
            if case .signature(let id) = lampe { return signature(id)?.signeLe == nil ? .jaune : .verte }
            return .verte
        }
        if prise.etape.demande || prise.etape == .coupe { return .jaune }
        switch page {
        case .sansVous, .rayon, .equipe, .salarie, .bulletins, .embauche, .lot: return .verte
        case .annee: return bilan?.fini == false ? .jaune : .verte
        case .geste(let id):
            let etat = geste(id)?.etat
            return etat == .recu || etat == .attend || etat == .lecture ? .verte : .jaune
        case .fournisseur(let clef): return (chez(clef)?.manquent ?? 0) > 0 ? .jaune : .verte
        case nil: return jeu.isEmpty ? .verte : .jaune
        }
    }

    /// Ce qu'il a déjà lu de la lettre à signer.
    var rampe: Rampe? {
        guard porte == .ouverte, etat == .pret, case .signature(let id)? = lampe else { return nil }
        return lettres[id].flatMap { $0.pages > 0 ? Rampe(lues: $0.dejaVues, sur: $0.pages) : nil }
    }

    var moisProchain: Int { aujourdhui.mois % 12 + 1 }

    /// Combien de papiers manquent.
    var pastille: Int { mois?.reste ?? 0 }
}
