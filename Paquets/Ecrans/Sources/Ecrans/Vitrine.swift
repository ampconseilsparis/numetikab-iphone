#if DEBUG
import Foundation
import Noyau
import SwiftUI

/// Un écran précis, sans rien qui bouge : GitHub le photographie à chaque envoi.
public enum Vitrine: String, CaseIterable, Sendable {
    case mail, code, codeFaux, acces
    case envoyer, dejaLa, dejaSans, sansVous, fini
    case fournisseur, sans, sansForce, retrouvee
    case releve, releveLu, mauvaisMois, caisse, caisseLue, unSoir, sansTicketZ, ouTrouver
    case demandes, demande, demandeSans, demandePage, demandeLue, demandeRecue, redemandee
    case photo, photoSeule, lue, pages, reunies, rafale, enMain, lus, trajet
    case doute, inconnu, garde, deja, coupe, refuse
    case autrement, rappel, rappelBloque
    case partage, partagePlusieurs, partageEnRoute, partageParti, partageSansAcces, partageRefus, partageFerme
    case annee, anneeMail, anneeSans, anneeEnvoye, anneeFichier, fichier, anneeChiffres, anneeDemandee
    case ticketCarte, ticketForce, bonne, commence
    case documents, rayon, courrier, claire, reponse
    case argent, etSi, etSiManque, votreMois, facture, factureLue, avances
    case equipe, salarie, bulletins, embauche
    case lot, signature, signatureLue, signer, signee
    case espace, fermer, fermee
    case vide, enAttente, horsLigne, panne, miseAJour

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

    /// Fait les mêmes gestes que le client, jusqu'à l'écran demandé.
    public func montrer(_ e: Espace, _ a: AppareilExemple) async {
        if porte == .ouverte || porte == .confirmer { await e.charger() }
        let geste = { (g: Geste.Genre) in e.bilan?.gestes.first { $0.genre == g } }

        switch self {
        case .acces, .envoyer, .miseAJour, .partage, .partagePlusieurs, .partageEnRoute, .partageParti, .partageSansAcces, .partageRefus, .partageFerme: break
        case .mail: e.mail = "nadia@exemple.fr"
        case .code, .codeFaux:
            e.mail = "nadia@exemple.fr"
            await e.recevoirCode()
            e.code = self == .code ? "1234" : "111111"
            if self == .codeFaux { await e.essayerCode() }
        case .fermee: e.fermePar = Exemple.cabinet

        case .dejaLa: e.ouvrir(.dejaLa)
        case .dejaSans:
            // Deux papiers qu'il a dit ne pas avoir.
            for (f, motif) in zip(e.mois?.achats ?? [], [Motif.perdue, .personnelle]) {
                if let p = f.manquants.first { e.repondre(.explique(paiement: p.id, motif: motif)) }
            }
            e.ouvrir(.dejaLa)
        case .sansVous: e.ouvrir(.sansVous)
        case .fini: await toutEnvoyer(e)
        case .fournisseur: if let f = e.mois?.fournisseurs.first { e.ouvrir(.fournisseur(f.id)) }
        case .releve, .releveLu, .mauvaisMois, .ouTrouver:
            guard let f = e.mois?.duMois.first(where: { $0.nature == .releve }), let p = f.manquants.first else { return }
            e.ouvrir(.fournisseur(f.id))
            if self == .ouTrouver { await e.montrerOu(p.jour, f) }
            if self == .mauvaisMois { a.erreur = .autreMois }
            if self == .releveLu || self == .mauvaisMois { await choisir(e, .papier(p.id)) }
        case .caisse, .caisseLue, .unSoir, .sansTicketZ:
            guard let f = e.mois?.duMois.first(where: { $0.nature == .ticketZ }), let p = f.manquants.first else { return }
            e.ouvrir(.fournisseur(f.id))
            if self == .unSoir { a.erreur = .unSoir }
            if self == .caisseLue || self == .unSoir { await prendre(e, .papier(p.id)) }
            guard self == .sansTicketZ else { break }
            e.montrer(.sansPapier(p.id))
            try? await Task.sleep(for: .milliseconds(80))
            e.motif = .sansTicketZ
        case .sans, .sansForce, .retrouvee:
            guard let f = e.mois?.fournisseurs.first, let p = f.manquants.first else { return }
            e.ouvrir(.fournisseur(f.id))
            if self == .retrouvee { return await e.expliquer(p.id, .dejaEnvoyee) }
            e.montrer(.sansPapier(p.id))
            guard self == .sansForce else { break }
            // Le client voit d'abord les réponses, puis il en touche une.
            try? await Task.sleep(for: .milliseconds(80))
            e.motif = .sansFacture

        case .demandes, .demande, .demandeSans, .demandePage, .demandeLue, .demandeRecue, .redemandee:
            // Le cabinet demande deux documents, en plus des papiers du mois.
            e.base.mois?.fournisseurs += a.pile.demandes
            e.base.mois?.attendus += a.pile.demandes.count
            e.recalculer()
            guard self != .demandes, let f = self == .redemandee ? e.mois?.documents.last : e.mois?.documents.first, let p = f.manquants.first else { break }
            e.ouvrir(.fournisseur(f.id))
            if self == .demandePage {
                await viser(e, .papier(p.id))
                await declencher(e, 1)
            }
            if self == .demandeLue || self == .demandeRecue { await prendre(e, .papier(p.id)) }
            if self == .demandeRecue { e.eteindre() }
            guard self == .demandeSans else { break }
            e.montrer(.sansPapier(p.id))
            try? await Task.sleep(for: .milliseconds(80))
            e.motif = .sansFacture

        case .photo: await viser(e, .papier(nil))
        case .photoSeule:
            a.seul = true
            await viser(e, .papier(nil))
        case .lue: await prendre(e, .papier(nil))
        case .pages, .reunies:
            // La première dit « Page 1 sur 3 », et le robot demande la suite.
            await viser(e, .papier("froid-1"))
            await declencher(e, self == .pages ? 1 : 3)
            guard self == .reunies else { break }
            e.prise.etape = .lit
        case .rafale, .enMain, .lus:
            // Trois factures d'une page, puis une de trois pages.
            await viser(e, .papier(nil))
            await declencher(e, self == .rafale ? 4 : 6)
            if self == .enMain { e.tenirPile() }
            if self == .lus { await e.terminer() }
        case .trajet: if let p = e.papiers.first(where: { $0.montant != nil }) { e.eclairer(.papier(p.id)) }
        case .doute, .inconnu:
            await viser(e, .papier(nil))
            guard let f = e.mois?.fournisseurs.first, let p = f.paiements.first else { return }
            let l = Lecture(nature: .facture, fournisseur: f.nom, jour: p.jour, montant: p.montant)
            _ = await a.prendre(e.sujet)
            e.prise.etape = self == .inconnu ? .inconnu(l) : .doute(l, f.paiements.prefix(2).map(\.id))
        case .garde:
            e.reseau = false
            await prendre(e, .papier(nil))
        case .deja:
            await viser(e, .papier(nil))
            _ = await a.prendre(e.sujet)
            e.prise.etape = .deja
        case .coupe:
            a.coupe = true
            await viser(e, .papier(nil))
        case .refuse:
            a.flou = true
            await choisir(e, .papier(nil))
        case .autrement: e.montrer(.autrement(.papier(nil)))
        case .rappel, .rappelBloque:
            if self == .rappelBloque { e.permis = false }
            e.montrer(.rappel)

        case .annee: e.ouvrir(.annee)
        case .anneeMail, .anneeSans, .anneeEnvoye:
            guard let g = geste(.mail) else { return }
            e.ouvrir(.annee)
            e.ouvrir(.geste(g.id))
            if self == .anneeSans { await e.passerOutre(g) }
            if self == .anneeEnvoye { e.noter(g, .demande) }
        case .ticketCarte, .ticketForce, .bonne, .commence:
            // Une seule facture à retrouver, ou dix-sept.
            guard let g = e.bilan?.gestes.first(where: { $0.id == (self == .commence ? "primeurs" : "froid") }) else { return }
            e.ouvrir(.annee)
            e.ouvrir(.geste(g.id))
            await prendre(e, .geste(g.id))
            if self == .ticketForce, case .carte(let l, _) = e.prise.etape { e.avertir(l) }
            if self == .bonne {
                e.reprendrePhoto()
                await net(e)
                await jusquAuBout(e)
            }
        case .anneeFichier, .fichier:
            guard let g = geste(.fichier) else { return }
            e.ouvrir(.annee)
            e.ouvrir(.geste(g.id))
            if self == .fichier { await e.lireFichier(g, [Cliche(lecture: Lecture(nature: .facture, fournisseur: g.nom), origine: .fichier)]) }
        case .anneeChiffres:
            guard let g = geste(.chiffres) else { return }
            e.ouvrir(.annee)
            e.ouvrir(.geste(g.id))
            e.stock = Montant(euros: 2340)
        case .anneeDemandee:
            e.ouvrir(.annee)
            // Un geste reçu, c'est le cabinet qui le dit.
            for g in e.bilan?.gestes ?? [] where g.genre != .mail { e.base.bilan?.noter(.recu, pour: g.id) }
            for g in e.bilan?.gestes ?? [] where g.genre == .mail { e.noter(g, .demande) }

        case .documents: e.onglet = .documents
        case .rayon:
            e.onglet = .documents
            if let r = e.documents.rayons.first { e.ouvrir(.rayon(r.id)) }
        case .courrier:
            e.onglet = .documents
            await prendre(e, .courrier)
        case .claire: e.onglet = .questions
        case .reponse:
            e.onglet = .questions
            if let idee = e.idees.first { await e.demander(idee) }
            if let c = try? await e.source.conversation() { e.recevoir(c) }

        case .argent: e.onglet = .argent
        case .etSi, .etSiManque:
            e.onglet = .argent
            e.envisager(self == .etSi ? .verser : .acheter)
        case .votreMois, .avances:
            e.onglet = .argent
            e.ouvrir(self == .avances ? .avances : .votreMois)
        case .facture, .factureLue:
            e.onglet = .argent
            e.ouvrir(.facture)
            e.facture.client = e.argent?.clients.last?.id
            e.facture.objet = e.argent?.aEncaisser.first?.objet ?? ""
            e.facture.montant = Montant(euros: 330)
            if self == .factureLue { e.eclairer(.facture) }
        case .equipe: e.onglet = .equipe
        case .salarie:
            e.onglet = .equipe
            if let s = e.equipe?.salaries.first(where: { !$0.absences.isEmpty }) { e.ouvrir(.salarie(s.id)) }
        case .bulletins, .embauche:
            e.onglet = .equipe
            e.ouvrir(self == .bulletins ? .bulletins : .embauche)
        case .lot:
            e.onglet = .documents
            if let l = e.gestion?.lots.first { e.ouvrir(.lot(l.id)) }
        case .signature, .signatureLue, .signer, .signee:
            e.onglet = .documents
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

        case .espace: e.montrer(.espace)
        case .fermer: e.montrer(.fermerAcces)
        case .vide:
            e.base = Manque()
            e.recalculer()
            e.papiers = []
        case .enAttente:
            e.reseau = false
            for _ in 0..<2 { await prendre(e, .papier(nil)) }
            e.eteindre()
        case .horsLigne: e.reseau = false
        case .panne: e.etat = .panne
        }
        if self != .retrouvee { e.mot = nil }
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

    private func viser(_ e: Espace, _ but: Prise.But) async {
        e.photographier(but)
        await net(e)
    }

    private func prendre(_ e: Espace, _ but: Prise.But) async {
        await viser(e, but)
        await jusquAuBout(e)
    }

    private func declencher(_ e: Espace, _ fois: Int) async {
        for _ in 0..<fois {
            await e.declencher()
            await net(e)
        }
    }

    /// Toutes les pages d'un papier, puis « Envoyer ».
    private func jusquAuBout(_ e: Espace) async {
        for _ in 0..<5 {
            await declencher(e, 1)
            if !e.prise.ouverte || !e.reste.attend { break }
        }
        if e.prise.ouverte { await e.terminer() }
        for _ in 0..<200 where e.prise.etape == .lit { try? await Task.sleep(for: .milliseconds(10)) }
    }

    private func choisir(_ e: Espace, _ but: Prise.But) async {
        e.choisir(.fichiers, pour: but)
        let encours: [Prise.Etape] = [.vise, .lit]
        for _ in 0..<200 where encours.contains(e.prise.etape) { try? await Task.sleep(for: .milliseconds(10)) }
    }

    /// Attend que le papier soit net.
    private func net(_ e: Espace) async {
        for _ in 0..<200 where e.prise.etape == .vise || !e.lectures.isEmpty { try? await Task.sleep(for: .milliseconds(10)) }
    }

    /// Le mois est complet : tout est arrivé, et la question a sa réponse.
    private func toutEnvoyer(_ e: Espace) async {
        for _ in 0..<40 {
            guard let p = e.mois?.aEnvoyer.first?.manquants.first else { break }
            await prendre(e, .papier(p.id))
            e.eteindre()
        }
        if let q = e.mois?.question { e.repondre(question: q.choix.first) }
    }
}

enum Exemple {
    static let cabinet = "AMP CONSEILS PARIS"
}
#endif
