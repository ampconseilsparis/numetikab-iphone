#if DEBUG
import Foundation
import Noyau
import SwiftUI

/// Un écran précis, sans rien qui bouge : GitHub le photographie à chaque envoi.
public enum Vitrine: String, CaseIterable, Sendable {
    case mail, code, codeFaux, acces
    case photo, photoVide, photoBouton, photoSeule, photoDocument, photoNomLong, lit, litFichier, lue, page, floue
    case pastille, rangee, pasDansLaListe, dejaRecue, garde
    case promis, promisPhoto, toutEstLa, fini, finiNovembre
    case carteReleve, carteTicketZ, carteFactures, carteFacture, carteDocument, carteQuestion, carteLettre, carteHeures, carteAnnee
    case dosLesquelles, dosPourquoi, dosMotif
    case ticketCarte, ticketForce, doute, mauvaisMois, unSoir, refuse, coupe
    case releves, relevesRecus, sansTicketZ, ouTrouver
    case achats, achatsToutes, achatsNovembre, achatsDemandees, ligne, ligneSeule, ligneArrivee, ligneSans, sans, sansForce, retrouvee, sansVous, papier
    case achatsPrepare, achatsBeaucoup, achatsCherche, achatsSomme, fournisseur, fournisseurBeaucoup, fournisseurReste, fournisseurTickets, photoFournisseur, anneeBeaucoup
    case documents, demandes, demandePhoto, demandePage, demandeSans, demandeRecue, rayon, lot, reserve
    case cabinet, reponse, courrier, equipe, salarie, bulletins, embauche
    case signature, signatureLue, signer, signee
    case annee, anneeMail, anneeSans, anneeEnvoye, anneeFichier, fichier, anneeChiffres, anneeDemandee, anneeTicket, anneeBonne, anneeCommence
    case autrement, rappel, rappelBloque, espace, fermer, fermee
    case partage, partagePlusieurs, partageEnRoute, partageParti, partageSansAcces, partageRefus, partageFerme
    case ouverture, rien, prepare, enAttente, horsLigne, panne, miseAJour

    /// La porte où l'application commence pour cet écran.
    public var porte: Porte {
        switch self {
        case .mail, .code, .codeFaux: .mail
        case .acces: .confirmer
        case .fermee: .fermee
        case .miseAJour: .miseAJour
        default: .ouverte
        }
    }

    /// La pastille reste sur la photo : c'est elle qu'on montre.
    private var montrePastille: Bool { [.pastille, .rangee, .pasDansLaListe, .dejaRecue, .garde, .ligneArrivee].contains(self) }

    /// Rien devant l'appareil : le cadre vide, et ce que le robot dit du mois.
    private var tableVide: Bool {
        switch self {
        case .photoVide, .photoBouton, .rangee, .pasDansLaListe, .dejaRecue, .garde, .promisPhoto, .toutEstLa, .fini, .finiNovembre, .demandePhoto, .anneeCommence,
             .ouverture, .rien, .prepare, .enAttente, .horsLigne, .panne: true
        default: false
        }
    }

    /// Fait les mêmes gestes que le client, jusqu'à l'écran demandé.
    public func montrer(_ e: Espace, _ a: AppareilExemple) async {
        // Un papier part tout de suite. Pour la pastille, il reste rattrapable.
        e.delai = self == .pastille ? 600 : 0
        if [.photoVide, .photoSeule].contains(self) { a.seul = true }
        if self != .ouverture, porte == .ouverte || porte == .confirmer { await e.charger() }
        await preparer(e, a)
        if self != .retrouvee { e.mot = nil }
        e.envol = nil
        if !montrePastille { e.partance = nil }
        if tableVide { vider(e) }
    }

    private func preparer(_ e: Espace, _ a: AppareilExemple) async {
        switch self {
        case .acces, .miseAJour, .ouverture, .partage, .partagePlusieurs, .partageEnRoute, .partageParti, .partageSansAcces, .partageRefus, .partageFerme: break
        case .mail: e.mail = "nadia@exemple.fr"
        case .code, .codeFaux:
            e.mail = "nadia@exemple.fr"
            await e.recevoirCode()
            e.code = self == .code ? "1234" : "111111"
            if self == .codeFaux { await e.essayerCode() }
        case .fermee: e.fermePar = Exemple.cabinet

        // L'appareil photo
        case .photo, .photoSeule, .photoVide, .photoBouton: await viser(e, .papier(nil))
        case .photoDocument:
            // Un document que le cabinet demande passe devant tout le reste.
            demander(e, a)
            await viser(e, .papier(nil))
        case .photoNomLong:
            reculer(e)
            carte(e) { chez($0)?.nom == Exemple.nomLong }
            await viser(e, .papier(nil))
        case .lit:
            // Prise, et la lecture n'est pas finie.
            await viser(e, .papier(nil))
            if let c = await a.prendre(e.sujet).first { e.prise.pile = [Prise.Photo(apercu: c)] }
        case .litFichier:
            e.photographier(.papier(nil))
            e.prise.origine = .fichier
            e.lire(1)
        case .lue:
            await viser(e, .papier(nil))
            _ = await a.prendre(e.sujet)
            e.prise.sujet = e.sujet
            e.prise.etape = .lit
        case .page:
            // Elle dit « Page 1 sur 3 » : le robot demande la suite.
            await viser(e, .papier("froid-1"))
            await declencher(e)
        case .floue:
            a.flou = true
            await viser(e, .papier(nil))
            await declencher(e)
        case .pastille, .rangee: await prendre(e, .papier(nil))
        case .pasDansLaListe, .dejaRecue:
            await viser(e, .papier(nil))
            e.partance = Partance(cliches: [Cliche(lecture: a.pile.factureRetrouvee)], deja: self == .dejaRecue, renvoyable: self == .dejaRecue, inconnu: self == .pasDansLaListe)
        case .garde, .enAttente:
            e.reseau = false
            for _ in 0..<(self == .garde ? 1 : 2) { await prendre(e, .papier(nil)) }
        case .horsLigne:
            e.reseau = false
            await viser(e, .papier(nil))
        case .panne:
            e.etat = .panne
            await viser(e, .papier(nil))
        case .rien, .prepare:
            vide(e, prepare: self == .prepare)
            await viser(e, .papier(nil))

        // Les cartes
        case .carteReleve: carte(e) { chez($0)?.nature == .releve }
        case .carteTicketZ: carte(e) { chez($0)?.nature == .ticketZ }
        case .carteFactures: carte(e, plusieurs)
        case .carteFacture: carte(e) { c in chez(c).map { $0.nature.estAchat && $0.paiements.count == 1 } ?? false }
        case .carteDocument:
            demander(e, a)
            carte(e) { chez($0)?.nature == .document }
        case .carteQuestion: carte(e) { $0.id.hasPrefix("question-") }
        case .carteLettre: carte(e) { $0.id.hasPrefix("lettre-") }
        case .carteHeures: carte(e) { $0.id.hasPrefix("heures-") }
        case .carteAnnee: carte(e) { $0.id.hasPrefix("annee-") }
        case .promis, .promisPhoto:
            carte(e, plusieurs)
            if let c = e.jeu.first { e.jeLai(c) }
            if self == .promisPhoto {
                e.aller(.photo)
                await calme(e)
            }
        case .dosLesquelles, .dosPourquoi, .dosMotif:
            carte(e, plusieurs)
            guard let c = e.jeu.first, let p = c.paiement else { return }
            e.jeNeLaiPas(c)
            guard self != .dosLesquelles else { break }
            e.demanderPourquoi(p.id)
            guard self == .dosMotif else { break }
            // Le client voit d'abord les réponses, puis il en touche une.
            try? await Task.sleep(for: .milliseconds(80))
            e.motif = .sansFacture
        case .toutEstLa: await toutEnvoyer(e)
        case .fini:
            await toutEnvoyer(e)
            // Ni lettre, ni heures, ni bilan : plus une seule carte.
            e.base.bilan = nil
            e.baseGestion = nil
            e.recalculer()

        case .finiNovembre:
            reculer(e)
            for f in e.base.mois?.fournisseurs ?? [] { for p in f.paiements { e.base.mois?.noter(.recu(papier: p.id), pour: p.id) } }
            e.base.mois?.question = nil
            e.base.mois?.prochaineDemande = nil
            e.base.bilan = nil
            e.baseGestion = nil
            e.recalculer()
            await viser(e, .papier(nil))

        // Ce que l'appareil demande
        case .ticketCarte, .ticketForce:
            await viser(e, .papier(nil))
            await e.recevoir([Cliche(lecture: a.pile.ticketCarte)])
            if self == .ticketForce { e.avertir(a.pile.ticketCarte) }
        case .doute:
            await viser(e, .papier(nil))
            guard let f = e.mois?.fournisseurs.first(where: { $0.nature.estAchat && $0.paiements.count > 1 }), let p = f.paiements.first else { return }
            let l = Lecture(nature: .facture, fournisseur: f.nom, jour: p.jour, montant: p.montant)
            e.enMain = Cliche(lecture: l)
            e.passer(.doute(l, f.paiements.prefix(2).map(\.id)))
        case .mauvaisMois:
            guard let p = premier(e, .releve) else { return }
            a.erreur = .autreMois
            e.toucher(.releves)
            await choisir(e, .papier(p.id))
        case .unSoir:
            guard let p = premier(e, .ticketZ) else { return }
            a.erreur = .unSoir
            await prendre(e, .papier(p.id))
        case .refuse:
            a.flou = true
            await choisir(e, .papier(nil))
        case .coupe:
            a.coupe = true
            await viser(e, .papier(nil))

        // Relevés
        case .releves: e.toucher(.releves)
        case .relevesRecus:
            e.toucher(.releves)
            for n in [Nature.releve, .ticketZ] {
                if let p = premier(e, n) { await prendre(e, .papier(p.id)) }
            }
        case .sansTicketZ:
            guard let p = premier(e, .ticketZ) else { return }
            e.toucher(.releves)
            await pourquoi(e, p, .sansTicketZ)
        case .ouTrouver:
            guard let f = e.mois?.fournisseurs.first(where: { $0.nature == .releve }) else { return }
            e.toucher(.releves)
            await e.montrerOu(f.paiements.first?.jour, f)

        // Achats
        case .achats, .achatsToutes:
            e.toucher(.achats)
            e.toutes = self == .achatsToutes
        case .achatsPrepare:
            vide(e, prepare: true)
            e.toucher(.achats)
        case .achatsNovembre:
            // Rien d'autre dans l'année. Une est arrivée, il n'a pas une autre : le compte les garde toutes.
            reculer(e)
            e.base.bilan = nil
            e.recalculer()
            e.toucher(.achats)
        case .achatsDemandees:
            e.toucher(.achats)
            // Un fournisseur dont tout est demandé, un autre dont il reste celles du mois.
            for g in (e.bilan?.gestes ?? []).filter({ $0.genre == .mail }).prefix(2) { e.noter(g, .demande) }
        case .ligneSeule:
            e.toucher(.achats)
            if case .une(let a)? = e.lignes(e.parFournisseur).aEnvoyer.last { e.ligne = a.id }
        case .achatsBeaucoup, .achatsCherche, .achatsSomme:
            beaucoup(e, a)
            e.toucher(.achats)
            if self == .achatsCherche { e.recherche = "du" }
            if self == .achatsSomme, let une = e.achats.first(where: \.aEnvoyer)?.montant { e.recherche = String(une.centimes / 100) }
        case .fournisseur, .fournisseurReste, .photoFournisseur:
            // Trois factures de décembre et dix-sept plus anciennes, qu'un seul mail peut demander.
            guard let f = e.mois?.fournisseurs.first(where: { $0.nature.estAchat && $0.paiements.count > 1 }) else { return }
            e.ouvrir(chez: f.clef)
            if self == .fournisseurReste, let g = e.chez(f.clef)?.geste { e.noter(g, .demande) }
            guard self == .photoFournisseur else { break }
            e.photographier(.papier(nil), chez: f.clef)
            await calme(e)
        case .fournisseurBeaucoup:
            beaucoup(e, a)
            if let c = e.parFournisseur.first { e.ouvrir(chez: c.id) }
        case .fournisseurTickets:
            // Le carburant : on ne sait pas qui a vendu, et chaque ligne dit sa station.
            beaucoup(e, a)
            guard let c = e.parFournisseur.first(where: { $0.geste?.unParUn == true && $0.manquent > 1 }) else { return }
            e.ouvrir(chez: c.id)
            e.ligne = e.montres(c).first?.achats.first?.id
        case .anneeBeaucoup:
            beaucoup(e, a)
            e.ouvrir(.annee, dans: .achats)
        case .ligne, .ligneArrivee, .ligneSans, .sans, .sansForce, .retrouvee:
            // Il en manque plusieurs chez ce fournisseur : la ligne s'ouvre sur sa page.
            guard let la = e.achats.last(where: \.aEnvoyer), let (f, p) = e.fournisseur(de: la.id) else { return }
            e.ouvrir(chez: f.clef)
            e.ligne = p.id
            switch self {
            case .ligneArrivee: await prendre(e, .papier(p.id))
            case .ligneSans: e.repondre(.explique(paiement: p.id, motif: .personnelle))
            case .sans: e.montrer(.sansPapier(p.id))
            case .sansForce: await pourquoi(e, p, .sansFacture)
            case .retrouvee: await e.expliquer(p.id, .dejaEnvoyee)
            default: break
            }
        case .sansVous:
            e.toucher(.achats)
            e.ouvrir(.sansVous)
        case .papier:
            e.toucher(.achats)
            if let p = e.papiers.first(where: { $0.montant != nil }) { e.eclairer(.papier(p.id)) }

        // Documents
        case .documents: e.toucher(.documents)
        case .demandes, .demandePhoto, .demandePage, .demandeSans, .demandeRecue:
            demander(e, a)
            e.toucher(.documents)
            guard let p = premier(e, .document) else { return }
            switch self {
            case .demandePhoto: await viser(e, .papier(p.id))
            case .demandePage, .demandeRecue:
                await viser(e, .papier(p.id))
                await declencher(e)
                if self == .demandeRecue { await finir(e) }
            case .demandeSans: await pourquoi(e, p, .sansFacture)
            default: break
            }
        case .rayon:
            e.toucher(.documents)
            if let r = e.documents.rayons.first { e.ouvrir(.rayon(r.id)) }
        case .lot:
            e.toucher(.documents)
            if let l = e.gestion?.lots.first { e.ouvrir(.lot(l.id)) }
        case .reserve:
            // Cette personne envoie les papiers, et ne voit rien d'autre.
            e.societe?.droits = .factures
            e.recalculer()
            e.toucher(.documents)
        case .bulletins:
            e.toucher(.documents)
            e.ouvrir(.bulletins)
        case .courrier:
            e.toucher(.documents)
            await prendre(e, .courrier)
        case .signature, .signatureLue, .signer, .signee:
            e.toucher(.documents)
            guard let s = e.aSigner.first else { return }
            e.eclairer(.signature(s.id))
            guard self != .signature else { break }
            // Il a déjà tout lu : la lettre se rouvre à la dernière page.
            e.lettres[s.id] = Lettre(pages: 1, vues: Set(0..<60))
            guard self != .signatureLue else { break }
            e.signe = true
            e.trace = [(0...70).map { i in
                let x = Double(i)
                return CGPoint(x: 60 + x * 3, y: 92 - sin(x / 4.2) * (44 - x * 0.5))
            }]
            if self == .signee { e.signer(s) }

        // Cabinet
        case .cabinet: e.toucher(.cabinet)
        case .reponse:
            e.toucher(.cabinet)
            if let idee = e.idees.first { await e.demander(idee) }
            if let c = try? await e.source.conversation() { e.recevoir(c) }
        case .equipe, .salarie, .embauche:
            e.toucher(.cabinet)
            e.ouvrir(.equipe)
            if self == .embauche { e.ouvrir(.embauche) }
            if self == .salarie, let s = e.equipe?.salaries.first(where: { !$0.absences.isEmpty }) { e.ouvrir(.salarie(s.id)) }
        case .espace, .fermer:
            e.toucher(.cabinet)
            e.montrer(self == .espace ? .espace : .fermerAcces)
        case .autrement: e.montrer(.autrement(.papier(nil)))
        case .rappel, .rappelBloque:
            if self == .rappelBloque { e.permis = false }
            e.montrer(.rappel)

        // L'année
        case .annee: e.ouvrir(.annee, dans: .achats)
        case .anneeMail, .anneeSans, .anneeEnvoye:
            guard let g = geste(e, .mail) else { return }
            if self == .anneeSans { await e.passerOutre(g) }
            if self == .anneeEnvoye { e.noter(g, .demande) }
        case .anneeTicket, .anneeBonne, .anneeCommence:
            // Une ancienne facture à retrouver, ou vingt à la suite.
            guard let g = e.geste(self == .anneeCommence ? "primeurs" : "froid"), let p = g.paiements?.first else { return }
            e.ouvrir(.annee, dans: .achats)
            e.ouvrir(e.page(de: g))
            guard self != .anneeCommence else {
                e.photographier(.papier(nil), chez: g.clef)
                await calme(e)
                return await declencher(e)
            }
            e.ligne = p.id
            await prendre(e, .papier(p.id))
            guard self == .anneeBonne else { break }
            // D'abord le ticket de carte, puis la vraie facture.
            e.reprendrePhoto()
            await calme(e)
            await declencher(e)
        case .anneeFichier, .fichier:
            guard let g = geste(e, .fichier) else { return }
            if self == .fichier { await e.lireFichier(g, [Cliche(lecture: Lecture(nature: .facture, fournisseur: g.nom), origine: .fichier)]) }
        case .anneeChiffres:
            if geste(e, .chiffres) != nil { e.stock = Montant(euros: 2340) }
        case .anneeDemandee:
            e.ouvrir(.annee, dans: .achats)
            // Un geste reçu, c'est le cabinet qui le dit.
            for g in e.bilan?.gestes ?? [] where g.genre != .mail { e.base.bilan?.noter(.recu, pour: g.id) }
            for g in e.bilan?.gestes ?? [] where g.genre == .mail { e.noter(g, .demande) }
        }
    }

    /// La petite fenêtre de « Partager », avec ce qu'une autre application vient de lui donner.
    public func colis(_ e: Espace) -> Colis? {
        let factures = (e.mois?.aEnvoyer ?? []).flatMap { f in f.paiements.map { Lecture(nature: f.nature, fournisseur: f.nom, jour: $0.jour, montant: $0.montant) } }.filter { $0.nature == .facture }
        let pages = factures.prefix(self == .partagePlusieurs ? 3 : 1).enumerated().map { i, l in
            let dessin = ImageRenderer(content: FeuilletVue(feuillet: Feuillet(l)))
            dessin.scale = 3
            return Colis.Page(id: i, nom: l.fournisseur ?? "", image: dessin.uiImage)
        }
        switch self {
        case .partage: return Colis(.arrive, chez: e.societe, pages: pages)
        case .partagePlusieurs: return Colis(.arrive, chez: e.societe, pages: pages, pris: pages.count)
        case .partageEnRoute: return Colis(.enRoute, chez: e.societe, pages: pages)
        case .partageParti: return Colis(.parti, chez: e.societe, pages: pages)
        case .partageFerme: return Colis(.explique, chez: e.societe, pages: pages, pris: 0, accesFerme: true)
        case .partageSansAcces: return Colis(.explique, chez: nil, pages: pages)
        case .partageRefus:
            let lourd = Colis.Laisse(nom: Textes.Factures.nom(.releve), raison: .tropLourd)
            return Colis(.explique, chez: e.societe, pages: [Colis.Page(id: 0, nom: lourd.nom)], pris: 4, laisses: [lourd])
        default: return nil
        }
    }

    // MARK: Les gestes du client

    private func viser(_ e: Espace, _ but: Prise.But) async {
        e.photographier(but)
        await calme(e)
    }

    private func declencher(_ e: Espace) async {
        await e.declencher()
        await calme(e)
    }

    /// Il retire son papier.
    private func vider(_ e: Espace) {
        e.taches[.viseur]?.cancel()
        e.compter(false)
        e.prise.etape = .vise
        e.prise.vus = 0
    }

    /// Toutes les pages d'un papier, jusqu'à ce qu'il parte ou pose une question.
    private func prendre(_ e: Espace, _ but: Prise.But) async {
        await viser(e, but)
        for _ in 0..<5 {
            await declencher(e)
            if !e.attendSuite { return }
        }
        await finir(e)
    }

    /// « C'est tout »
    private func finir(_ e: Espace) async {
        e.terminer()
        await calme(e)
    }

    private func choisir(_ e: Espace, _ but: Prise.But) async {
        e.choisir(.fichiers, pour: but)
        await calme(e)
    }

    /// Attend que plus rien ne se lise ni ne se range, et que l'appareil voie de nouveau quelque chose. Quand tout est arrivé, il n'y a plus rien à voir.
    private func calme(_ e: Espace) async {
        for _ in 0..<300 {
            let etape = e.prise.etape
            let lit = !e.lectures.isEmpty || e.trie || etape == .lit || etape == .prend
            let range = e.prise.retient && !e.attendSuite && !etape.demande
            if !lit, !range, !e.regarde || etape != .vise || e.sujet.quoi == .papiers([]) { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    /// Cette carte devant, les autres derrière.
    private func carte(_ e: Espace, _ devant: (AFaire) -> Bool) {
        e.remis = e.jeu.filter { !devant($0) }.map(\.id)
        e.aller(.cartes)
    }

    private func chez(_ c: AFaire) -> Fournisseur? { if case .papiers(let f) = c.quoi { f } else { nil } }
    private func plusieurs(_ c: AFaire) -> Bool { chez(c).map { $0.nature.estAchat && $0.paiements.count > 1 } ?? false }

    /// Le papier qui manque, de cette nature.
    private func premier(_ e: Espace, _ n: Nature) -> Paiement? { e.mois?.fournisseurs.first { $0.nature == n }?.manquants.first }

    /// Ouvre ce geste de l'année : ses factures une par une, ou le stock et la caisse.
    private func geste(_ e: Espace, _ genre: Geste.Genre) -> Geste? {
        guard let g = e.bilan?.gestes.first(where: { $0.genre == genre }) else { return nil }
        e.ouvrir(.annee, dans: .achats)
        e.ouvrir(e.page(de: g))
        return g
    }

    /// Une société qu'on vient d'ouvrir : aucun papier, aucune demande. Ses achats sont peut-être encore à lire.
    private func vide(_ e: Espace, prepare: Bool) {
        e.base = Manque(enPreparation: prepare)
        e.baseGestion = nil
        e.recalculer()
        e.papiers = []
    }

    /// La même société, à qui il manque plus de quatre cents factures.
    private func beaucoup(_ e: Espace, _ a: AppareilExemple) {
        guard let m = a.pile.beaucoup else { return }
        e.base = m
        e.recalculer()
    }

    /// Le panneau « Je ne l'ai pas », avec la réponse qu'il touche.
    private func pourquoi(_ e: Espace, _ p: Paiement, _ motif: Motif) async {
        e.montrer(.sansPapier(p.id))
        try? await Task.sleep(for: .milliseconds(80))
        e.motif = motif
    }

    /// Le cabinet demande deux documents, en plus des papiers du mois.
    private func demander(_ e: Espace, _ a: AppareilExemple) {
        e.base.mois?.fournisseurs += a.pile.demandes
        e.base.mois?.attendus += a.pile.demandes.count
        e.recalculer()
    }

    /// Le cabinet demande les papiers du mois d'avant, et l'un des fournisseurs porte un nom bien plus long que les autres.
    private func reculer(_ e: Espace) {
        guard var m = e.base.mois else { return }
        for f in m.fournisseurs.indices {
            for p in m.fournisseurs[f].paiements.indices {
                m.fournisseurs[f].paiements[p].jour = m.fournisseurs[f].paiements[p].jour.flatMap { Jour(annee: 2026, mois: 11, jour: min($0.jour, 30)) }
            }
        }
        let achats = m.fournisseurs.indices.filter { m.fournisseurs[$0].nature.estAchat }
        if let long = achats.last { m.fournisseurs[long].nom = Exemple.nomLong }
        let uns = achats.compactMap { m.fournisseurs[$0].paiements.first?.id }
        if let arrive = uns.first { m.noter(.recu(papier: arrive), pour: arrive) }
        if uns.count > 2 { m.noter(.explique(.dejaEnvoyee), pour: uns[1]) }
        e.base.mois = m
        e.recalculer()
    }

    /// Tous les papiers du mois sont arrivés, et la question a sa réponse.
    private func toutEnvoyer(_ e: Espace) async {
        for _ in 0..<40 {
            guard let p = e.mois?.aEnvoyer.first?.manquants.first else { break }
            await prendre(e, .papier(p.id))
        }
        if let q = e.mois?.question { e.repondre(question: q.choix.first) }
        await calme(e)
    }
}

enum Exemple {
    static let cabinet = "AMP CONSEILS PARIS"
    static let nomLong = "ETABLISSEMENTS MOREAU ET FILS DISTRIBUTION"
}
#endif
