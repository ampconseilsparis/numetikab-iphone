import Foundation
import Noyau
import SwiftUI

/// Envoyer un papier, ou dire pourquoi on ne l'a pas.
extension Espace {
    // MARK: Prendre en photo

    func photographier(_ but: Prise.But) {
        prise = Prise(but: but)
        essaiPhoto = 0
        eclairer(.prise)
        viser()
    }

    /// Un ou plusieurs papiers sous la lampe.
    func basculerPlusieurs() {
        withAnimation(mouvement(.bref)) {
            prise.plusieurs.toggle()
            prise.etape = .vise
            prise.vus = 0
        }
        viser()
    }

    func viser() {
        taches[.viseur]?.cancel()
        prise.etape = .vise
        taches[.viseur] = Task {
            guard await appareil.ouvrir() else {
                prise.etape = .coupe
                return
            }
            for await vus in appareil.voir(sujet) {
                guard !Task.isCancelled, prise.etape == .vise || prise.etape == .net else { return }
                withAnimation(mouvement(.bref)) {
                    prise.vus = vus
                    prise.etape = vus > 0 ? .net : .vise
                }
            }
        }
    }

    var sujet: Sujet {
        // Sans paiement précis, un relevé passe après les factures : il se choisit plutôt dans un fichier.
        let manquants = mois?.aEnvoyer.flatMap(\.manquants) ?? []
        let attendus = (manquants.filter { $0.montant != nil } + manquants.filter { $0.montant == nil }).map(\.id)
        let quoi: Sujet.Quoi = switch prise.but {
        case .papier(let p?): .papiers([p] + attendus.filter { $0 != p })
        case .papier(nil): .papiers(attendus)
        case .geste(let g): .geste(g)
        case .courrier: .courrier
        case .stock: .stock
        }
        return Sujet(quoi: quoi, connus: mois?.fournisseurs.map(\.nom) ?? [], plusieurs: prise.plusieurs, essai: essaiPhoto)
    }

    func declencher() async {
        guard prise.etape == .net || prise.etape == .vise else { return }
        taches[.viseur]?.cancel()
        withAnimation(mouvement(.bref)) { prise.etape = .lit }
        await recevoir(appareil.prendre(sujet))
    }

    /// Choisir dans l'iPhone, au lieu de photographier.
    func choisir(_ quoi: Selecteur, pour but: Prise.But) {
        prise = Prise(but: but)
        essaiPhoto = 0
        panneau = nil
        guard let deja = appareil.echantillon(sujet, origine: quoi == .photos ? .photo : .fichier) else {
            selecteur = quoi
            return
        }
        Task { await recevoirChoix(deja) }
    }

    /// Les fichiers que l'iPhone vient de rendre.
    func recevoirFichiers(_ fichiers: [Data], origine: Papier.Origine) async {
        guard !fichiers.isEmpty else { return }
        await recevoirChoix(appareil.lire(fichiers, sujet, origine: origine))
    }

    private func recevoirChoix(_ cliches: [Cliche]) async {
        if case .geste(let id) = prise.but, let g = geste(id), g.genre == .fichier {
            return await lireFichier(g, cliches.first?.fichier ?? Data())
        }
        await recevoir(cliches)
    }

    /// Des photos, un fichier, un partage : tout passe ici.
    func recevoir(_ cliches: [Cliche]) async {
        prise.etape = .lit
        if lampe != .prise {
            prise.vus = cliches.count
            prise.plusieurs = cliches.count > 1
            eclairer(.prise)
        }
        guard let premier = cliches.first else { return viser() }
        if let refus = premier.refus { return passer(.refus(refus)) }

        switch prise.but {
        case .courrier: return await recevoirCourrier(premier)
        case .stock: return await lireStock(premier)
        case .geste(let id):
            await patienter(1.1)
            enMain = premier
            return passer(premier.lecture.nature == .ticketCarte ? .carte(premier.lecture, force: false) : .bonne(premier.lecture), reussi: premier.lecture.nature != .ticketCarte, geste: id)
        case .papier: break
        }

        if premier.lecture.nature == .courrier, cliches.count == 1 { return await recevoirCourrier(premier) }
        guard let mois else { return await deposer(cliches.map { ($0, nil) }) }

        var liste = mois.fournisseurs, prets: [(Cliche, Paiement.ID?)] = []
        for c in cliches {
            if cliches.count == 1, c.lecture.nature == .ticketCarte {
                enMain = c
                return passer(.carte(c.lecture, force: false))
            }
            switch Rapprochement.chercher(c.lecture, dans: liste) {
            case .sur(let p):
                prets.append((c, p))
                // Deux photos de suite ne vont pas sur le même paiement.
                for i in liste.indices { liste[i].paiements.removeAll { $0.id == p } }
            case .aConfirmer(let choix) where cliches.count == 1:
                enMain = c
                return passer(.doute(c.lecture, choix))
            case .inconnu where cliches.count == 1:
                enMain = c
                return passer(.inconnu(c.lecture))
            default: prets.append((c, nil))
            }
        }
        await deposer(prets)
    }

    private func passer(_ e: Prise.Etape, reussi: Bool = false, geste: Geste.ID? = nil) {
        withAnimation(mouvement(.glisse)) { prise.etape = e }
        if reussi { reussites += 1 }
        if let geste, case .bonne = e {
            bilan?.noter(.recu, pour: geste)
            Task { try? await source.noter(geste, .recu) }
        }
    }

    /// Le client a montré le bon paiement, ou aucun.
    func trancher(_ paiement: Paiement.ID?) async {
        guard let c = enMain else { return }
        enMain = nil
        withAnimation(mouvement(.bref)) { prise.etape = .lit }
        await deposer([(c, paiement)])
    }

    private func deposer(_ liste: [(Cliche, Paiement.ID?)]) async {
        var recus: [Papier.ID] = []
        for (c, paiement) in liste {
            let depot = Depot(fichier: c.fichier, lecture: c.lecture, origine: c.origine, paiement: paiement)
            guard reseau else {
                mettreEnAttente(depot, pages: c.pages)
                continue
            }
            do {
                let papier = try await source.deposer(depot)
                papiers.insert(papier, at: 0)
                if let paiement { mois?.noter(.recu(papier: papier.id), pour: paiement) }
                recus.append(papier.id)
                suivre(papier.id)
            } catch {
                mettreEnAttente(depot, pages: c.pages)
            }
        }
        guard !recus.isEmpty else {
            // Pas de réseau : c'est gardé, on le dit, et on passe au suivant.
            return eteindre()
        }
        reussites += 1
        withAnimation(mouvement(.glisse)) {
            neufs = recus.count
            prise.etape = .lus(recus)
        }
    }

    private func mettreEnAttente(_ depot: Depot, pages: Int) {
        let cle = depot.empreinte
        let envoi = Envoi(empreinte: cle, nom: depot.lecture.fournisseur ?? "", octets: max(1, depot.fichier.count), pages: pages, paiement: depot.paiement)
        guard case .accepte = file.ajouter(envoi) else { return dire(Paroles.dejaRecue) }
        attente[cle] = depot
        if let p = depot.paiement { mois?.noter(.recu(papier: cle), pour: p) }
    }

    /// Le réseau revient : tout ce qui attendait part, dans l'ordre.
    func rattraper() async {
        file.reprendre()
        while let envoi = file.prochain(a: .now, reseau: reseau), let depot = attente[envoi.id] {
            file.avance(envoi.id, 0)
            do {
                let papier = try await source.deposer(depot)
                file.recu(envoi.id)
                attente[envoi.id] = nil
                papiers.insert(papier, at: 0)
                if let p = depot.paiement { mois?.noter(.recu(papier: papier.id), pour: p) }
                suivre(papier.id)
            } catch {
                file.echoue(envoi.id, a: .now)
            }
        }
    }

    private func suivre(_ id: Papier.ID) {
        taches[.suivi(id)] = Task {
            for await p in await source.suivre(id) {
                guard let i = papiers.firstIndex(where: { $0.id == id }) else { return }
                withAnimation(mouvement(.route)) { papiers[i] = p }
            }
            taches[.suivi(id)] = nil
        }
    }

    /// « Photo suivante » : le papier suivant de la liste.
    func suivante() {
        neufs = 0
        withAnimation(mouvement(.glisse)) { prise = Prise(but: .papier(nil), plusieurs: false) }
        viser()
    }

    func reprendrePhoto() {
        essaiPhoto += 1
        withAnimation(mouvement(.glisse)) { prise.etape = .vise }
        viser()
    }

    // MARK: Le ticket de carte

    /// « Je n'ai que ça » : on dit d'abord ce qu'on y perd.
    func avertir(_ l: Lecture) { passer(.carte(l, force: true)) }

    /// « Je sais » : le ticket est gardé et la dépense aussi, sans la TVA.
    func accepterTicket(_ l: Lecture) async {
        if let g = gesteVise {
            noter(g, .force)
        } else if let paiement = paiementVise(l) {
            mois?.noter(.explique(.sansFacture), pour: paiement)
            try? await source.expliquer(paiement, .sansFacture)
        }
        _ = try? await source.deposer(Depot(fichier: enMain?.fichier ?? Data(), lecture: l))
        terminerGeste()
        dire(Paroles.pris(collaborateur))
    }

    /// « Demander un double » : le mail est déjà écrit.
    func demanderDouble() async {
        let l = enMain?.lecture
        if let g = gesteVise {
            terminerGeste()
            await ecrire(g)
        } else if let l, let paiement = paiementVise(l) {
            eteindre()
            await expliquer(paiement, .perdue)
        } else {
            eteindre()
        }
    }

    private var gesteVise: Geste? { if case .geste(let id) = prise.but { geste(id) } else { nil } }

    private func paiementVise(_ l: Lecture) -> Paiement.ID? {
        if case .papier(let p?) = prise.but { return p }
        guard let mois, case .sur(let p) = Rapprochement.chercher(l, dans: mois.fournisseurs) else { return nil }
        return p
    }

    // MARK: Je ne l'ai pas

    func expliquer(_ paiement: Paiement.ID, _ motif: Motif) async {
        guard let (f, _) = fournisseur(de: paiement) else { return }
        if motif == .dejaEnvoyee { return await retrouver(paiement, f) }
        withAnimation(mouvement(.glisse)) {
            mois?.noter(.explique(motif), pour: paiement)
            panneau = nil
        }
        try? await source.expliquer(paiement, motif)
        if motif == .perdue {
            dire(Paroles.mailPret)
            _ = await services.ecrire(double(f, paiement))
        } else {
            dire(Paroles.merci)
        }
        refermerFicheReglee()
    }

    private func retrouver(_ paiement: Paiement.ID, _ f: Fournisseur) async {
        cherche = true
        mot = nil
        let r = (try? await source.chercher(paiement)) ?? Recherche()
        cherche = false
        withAnimation(mouvement(.glisse)) {
            panneau = nil
            if let ou = r.trouve {
                retrouves[paiement] = ou
                mois?.noter(.recu(papier: "retrouve-" + paiement), pour: paiement)
                neufs = 1
            } else if r.dit == nil {
                mois?.noter(.explique(.dejaEnvoyee), pour: paiement)
            }
        }
        if r.trouve != nil {
            reussites += 1
            dire(Paroles.trouve)
        } else if let dit = r.dit {
            dire(Parole(dit, .yeux(.bas)), pendant: 4.2)
        } else {
            try? await source.expliquer(paiement, .dejaEnvoyee)
            dire(Paroles.pasTrouve(f.nature, collaborateur))
        }
        refermerFicheReglee()
    }

    /// « Changer » : le papier est peut-être là, finalement.
    func changer(_ paiement: Paiement.ID) {
        withAnimation(mouvement(.glisse)) { mois?.noter(nil, pour: paiement) }
        Task { try? await source.revenir(paiement) }
    }

    /// Le mail pour demander un double à un fournisseur.
    private func double(_ f: Fournisseur, _ paiement: Paiement.ID) -> Courriel {
        let p = f.paiements.first { $0.id == paiement }
        return Courriel(a: f.nom, objet: Textes.SansPapier.objetDouble(p?.jour, societe: societe?.nom ?? ""),
                        corps: Textes.SansPapier.corpsDouble(p?.jour, p?.montant, reponse: societe?.adressePapiers ?? "", signature: signature))
    }

    var signature: String { Textes.Bilan.signature(accueil?.personne.entier ?? "", societe?.nom ?? "") }

    // MARK: Le reste du mois

    func repondre(_ choix: String?) {
        guard let q = mois?.question else { return }
        withAnimation(mouvement(.glisse)) { mois?.question?.reponse = choix }
        if choix != nil { dire(Paroles.merci) }
        Task { try? await source.repondre(q.id, choix) }
    }

    func confier(_ p: Proposition.ID, _ oui: Bool) {
        guard let i = mois?.propositions.firstIndex(where: { $0.id == p }) else { return }
        withAnimation(mouvement(.bref)) { mois?.propositions[i].acceptee = oui }
        Task { try? await source.confier(p, oui) }
    }

    func garderRappel(_ r: Rappel) {
        rappel = r
        montrer(nil)
        dire(Paroles.rappelGarde(r))
        Task {
            try? await source.regler(r)
            await services.rappeler(r, pastille)
        }
    }

    // MARK: Autrement

    func copierAdresse() {
        services.copier(societe?.adressePapiers ?? "")
        montrer(nil)
        dire(Paroles.adresseCopiee, pendant: 4.2)
    }

    func montrerPartage() {
        montrer(nil)
        dire(Paroles.dansLaListe, pendant: 4.2)
    }

    /// Les papiers déjà là, du plus récent au plus ancien, avec ce que cherche le client.
    var trouves: [Papier] {
        let mots = recherche.simplifie.split(separator: " ").map(String.init)
        guard !mots.isEmpty else { return papiers }
        return papiers.filter { p in
            let ou = [p.fournisseur, p.montant?.complet ?? "", p.jour.long, p.comptee ?? ""].joined(separator: " ").simplifie.replacing("\u{202f}", with: " ").replacing("\u{a0}", with: " ")
            let colle = ou.replacing(" ", with: "")
            return mots.allSatisfy { ou.contains($0) || colle.contains($0) }
        }
    }
}

extension Depot {
    /// Le même papier donne la même empreinte : il ne part pas deux fois.
    var empreinte: String {
        guard fichier.isEmpty else { return Empreinte.de(fichier) }
        return [lecture.fournisseur ?? "", lecture.numero ?? "", lecture.montant?.complet ?? "", paiement ?? ""].joined(separator: "|")
    }
}
