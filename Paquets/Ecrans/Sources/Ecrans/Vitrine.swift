#if DEBUG
import Noyau
import SwiftUI

/// Un écran précis, sans rien qui bouge : GitHub le photographie à chaque envoi.
public enum Vitrine: String, CaseIterable, Sendable {
    case mail, code, codeFaux, acces
    case envoyer, dejaLa, sansVous, fini
    case fournisseur, sans, sansForce, retrouvee
    case photo, lue, plusieurs, lus, trajet
    case doute, inconnu, coupe, refuse
    case autrement, partage, rappel
    case annee, anneeMail, anneeSans, anneeEnvoye, anneeFichier, fichier, anneeChiffres, anneeDemandee
    case ticketCarte, ticketForce, bonne
    case documents, rayon, courrier, claire, reponse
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
        e.revient = false
        if porte == .ouverte || porte == .confirmer { await e.charger() }
        let geste = { (g: Geste.Genre) in e.bilan?.gestes.first { $0.genre == g } }

        switch self {
        case .acces, .envoyer, .miseAJour: break
        case .mail: e.mail = "nadia@exemple.fr"
        case .code, .codeFaux:
            e.mail = "nadia@exemple.fr"
            await e.recevoirCode()
            e.code = self == .code ? "1234" : "111111"
            if self == .codeFaux { await e.essayerCode() }
        case .fermee: e.fermePar = Exemple.cabinet

        case .dejaLa: e.volet = .dejaLa
        case .sansVous: e.ouvrir(.sansVous)
        case .fini: await toutEnvoyer(e)
        case .fournisseur: if let f = e.mois?.fournisseurs.first { e.ouvrir(.fournisseur(f.id)) }
        case .sans, .sansForce, .retrouvee:
            guard let f = e.mois?.fournisseurs.first, let p = f.manquants.first else { return }
            e.ouvrir(.fournisseur(f.id))
            if self == .retrouvee { return await e.expliquer(p.id, .dejaEnvoyee) }
            e.montrer(.sansPapier(p.id))
            if self == .sansForce { e.motif = .sansFacture }

        case .photo: await viser(e, .papier(nil))
        case .lue: await prendre(e, .papier(nil))
        case .plusieurs, .lus:
            await viser(e, .papier(nil))
            e.basculerPlusieurs()
            await net(e)
            if self == .lus { await e.declencher() }
        case .trajet: if let p = e.papiers.first(where: { $0.montant != nil }) { e.eclairer(.papier(p.id)) }
        case .doute, .inconnu:
            await viser(e, .papier(nil))
            guard let f = e.mois?.fournisseurs.first, let p = f.paiements.first else { return }
            let l = Lecture(nature: .facture, fournisseur: f.nom, jour: p.jour, montant: p.montant)
            _ = await a.prendre(e.sujet)
            e.prise.etape = self == .inconnu ? .inconnu(l) : .doute(l, f.paiements.prefix(2).map(\.id))
        case .coupe:
            a.coupe = true
            await viser(e, .papier(nil))
        case .refuse:
            a.flou = true
            await prendre(e, .papier(nil))
        case .autrement: e.montrer(.autrement(.papier(nil)))
        case .partage: await e.partager([], revenir: {}, ouvrir: {})
        case .rappel: e.montrer(.rappel)

        case .annee: e.ouvrir(.annee)
        case .anneeMail, .anneeSans, .anneeEnvoye, .ticketCarte, .ticketForce, .bonne:
            guard let g = geste(.mail) else { return }
            e.ouvrir(.annee)
            e.ouvrir(.geste(g.id))
            switch self {
            case .anneeSans: await e.passerOutre(g)
            case .anneeEnvoye: e.noter(g, .demande)
            case .ticketCarte: await prendre(e, .geste(g.id))
            case .ticketForce:
                await prendre(e, .geste(g.id))
                if case .carte(let l, _) = e.prise.etape { e.avertir(l) }
            case .bonne:
                await prendre(e, .geste(g.id))
                e.reprendrePhoto()
                await net(e)
                await e.declencher()
            default: break
            }
        case .anneeFichier, .fichier:
            guard let g = geste(.fichier) else { return }
            e.ouvrir(.annee)
            e.ouvrir(.geste(g.id))
            if self == .fichier { await e.lireFichier(g, Data()) }
        case .anneeChiffres:
            guard let g = geste(.chiffres) else { return }
            e.ouvrir(.annee)
            e.ouvrir(.geste(g.id))
            e.stock = Montant(euros: 2340)
        case .anneeDemandee:
            e.ouvrir(.annee)
            for g in e.bilan?.gestes ?? [] { e.noter(g, g.genre == .mail ? .demande : .recu) }

        case .documents: e.onglet = .documents
        case .rayon:
            e.onglet = .documents
            if let r = e.documents.rayons.first { e.ouvrir(.rayon(r.id)) }
        case .courrier: await prendre(e, .courrier)
        case .claire: e.onglet = .questions
        case .reponse:
            e.onglet = .questions
            if let idee = e.idees.first { await e.demander(idee) }

        case .espace: e.montrer(.espace)
        case .fermer: e.montrer(.fermerAcces)
        case .vide:
            e.mois = nil
            e.bilan = nil
            e.papiers = []
        case .enAttente:
            e.reseau = false
            for _ in 0..<2 { await prendre(e, .papier(nil)) }
        case .horsLigne: e.reseau = false
        case .panne: e.etat = .panne
        }
        e.mot = garde(e)
    }

    /// Une phrase qui passe resterait figée à l'écran : on garde celle du lieu, sauf quand c'est elle qu'on veut voir.
    private func garde(_ e: Espace) -> Parole? { self == .retrouvee ? e.mot : nil }

    private func viser(_ e: Espace, _ but: Prise.But) async {
        e.photographier(but)
        await net(e)
    }

    private func prendre(_ e: Espace, _ but: Prise.But) async {
        await viser(e, but)
        await e.declencher()
    }

    /// Attend que le papier soit net.
    private func net(_ e: Espace) async {
        for _ in 0..<200 where e.prise.etape == .vise { try? await Task.sleep(for: .milliseconds(10)) }
    }

    /// Le mois est complet : tout est arrivé, et la question a sa réponse.
    private func toutEnvoyer(_ e: Espace) async {
        while let p = e.mois?.aEnvoyer.first?.manquants.first {
            await prendre(e, .papier(p.id))
            e.eteindre()
        }
        if let q = e.mois?.question { e.repondre(q.choix.first) }
    }
}

private enum Exemple {
    static let cabinet = "AMP CONSEILS PARIS"
}
#endif
