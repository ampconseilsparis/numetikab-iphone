import Foundation
import Noyau
import SwiftUI

/// Envoyer un papier, ou dire pourquoi on ne l'a pas.
extension Espace {
    // MARK: Prendre en photo

    /// `parJour` : il vient de dire qu'il a un ticket Z par soir.
    func photographier(_ but: Prise.But, parJour: Bool = false) {
        // Des photos prises et jamais envoyées passent d'abord.
        if reprendrePile() { return }
        commencer(but)
        prise.parJour = parJour
        eclairer(.prise)
        viser()
    }

    private func commencer(_ but: Prise.But) {
        prise = Prise(but: but)
        enMain = nil
        neufs = 0
        // Plusieurs factures pour un même geste : dans la démonstration, la suivante est une autre.
        essaiPhoto = gesteVise.map { ($0.recus ?? 0) + ($0.enRoute ?? 0) } ?? 0
    }

    /// Cette prise est-elle encore sous la lampe ? Il a pu la fermer, ou en commencer une autre.
    func estLa(_ id: UUID) -> Bool { prise.id == id && lampe == .prise }

    /// Combien il reste à prendre ici : dans le mois, ou pour ce geste de l'année.
    var aPrendreEncore: Int {
        if case .papier = prise.but { return max(enMorceaux == nil ? 0 : 1, mois?.reste ?? 0) }
        guard let g = gesteVise, !g.suffitDUn, g.etat != .recu else { return 0 }
        return g.aTrouver
    }

    /// Le papier qui vient de partir n'est qu'un morceau de son mois : la suite se prend dans la foulée.
    var enMorceaux: Papier? {
        guard case .lus(let ids) = prise.etape, let p = ids.last.flatMap(papier), p.nature.duMois, !p.couvreUnMois else { return nil }
        return p
    }

    func viser() {
        taches[.viseur]?.cancel()
        compter(false)
        prise.etape = .vise
        prise.vus = 0
        prise.sujet = nil
        let id = prise.id
        taches[.viseur] = Task {
            let ouvert = await appareil.ouvrir()
            guard !Task.isCancelled, estLa(id) else {
                // Fermé pendant que l'appareil s'allumait : il ne reste pas allumé.
                if lampe != .prise { appareil.fermer() }
                return
            }
            guard ouvert else {
                prise.etape = .coupe
                return
            }
            // Le papier d'avant est encore devant lui : il faut qu'un autre arrive.
            var declic = DeclicSeul(premier: prise.pile.isEmpty)
            for await vus in appareil.voir(sujet) {
                guard !Task.isCancelled, estLa(id), prise.etape == .vise || prise.etape == .net else { return }
                withAnimation(mouvement(.bref)) {
                    prise.vus = vus
                    prise.etape = vus > 0 ? .net : .vise
                }
                compter(declic.voir(vus, a: ProcessInfo.processInfo.systemUptime) && appareil.seul)
            }
        }
    }

    /// Le papier ne bouge plus : l'anneau se remplit, puis la photo part. S'il bouge, tout s'arrête.
    private func compter(_ oui: Bool) {
        taches[.declic]?.cancel()
        if prise.compte != oui { withAnimation(mouvement(.bref)) { prise.compte = oui } }
        guard oui, !fige else { return }
        let id = prise.id
        taches[.declic] = Task {
            try? await Task.sleep(for: .seconds(DeclicSeul.compte))
            guard !Task.isCancelled, estLa(id), prise.compte, prise.etape == .net else { return }
            // Dans une tâche à elle : celle-ci s'arrête dès que l'appareil vise la photo suivante.
            Task { await declencher() }
        }
    }

    /// Ce qu'il photographie. Une fois la photo prise, ça ne bouge plus, même si la liste avance.
    var sujet: Sujet {
        if let pris = prise.sujet { return pris }
        // Sans paiement précis, un relevé passe après les factures : il se choisit plutôt dans un fichier.
        let manquants = mois?.aEnvoyer.flatMap(\.manquants) ?? []
        let attendus = (manquants.filter { $0.montant != nil } + manquants.filter { $0.montant == nil }).map(\.id)
        var connus = nomsConnus
        let quoi: Sujet.Quoi
        switch prise.but {
        case .papier(let p?): quoi = .papiers([p] + attendus.filter { $0 != p })
        case .papier(nil): quoi = .papiers(attendus)
        case .geste(let g):
            quoi = .geste(g)
            if let g = geste(g) { connus = [g.nom, g.destinataire].compactMap { $0 } }
        case .courrier: quoi = .courrier
        case .stock: quoi = .stock
        }
        return devant(quoi, connus: connus)
    }

    /// Les noms à reconnaître sur un papier. « Kbis » n'en est pas un : il s'écrit aussi en bas d'une facture.
    var nomsConnus: [String] { mois?.fournisseurs.filter { $0.nature != .document }.map(\.nom) ?? [] }

    func declencher() async {
        guard prise.etape == .net || prise.etape == .vise else { return }
        taches[.viseur]?.cancel()
        compter(false)
        // Le stock est un chiffre à lire, pas un papier à envoyer.
        guard prise.but == .stock else { return await empiler() }
        let id = prise.id, pris = sujet
        prise.sujet = pris
        withAnimation(mouvement(.bref)) { prise.etape = .lit }
        let cliches = await appareil.prendre(pris)
        guard estLa(id) else { return }
        await recevoir(cliches)
    }

    /// Choisir dans l'iPhone, au lieu de photographier.
    func choisir(_ quoi: Selecteur, pour but: Prise.But) {
        commencer(but)
        prise.origine = quoi == .photos ? .photo : .fichier
        montrer(nil)
        guard let deja = appareil.echantillon(sujet, origine: prise.origine) else {
            selecteur = quoi
            return
        }
        Task { await recevoirChoix(deja) }
    }

    /// Un autre fichier, à la place de celui-ci ou à sa suite. La lampe s'éteint d'abord : l'iPhone montre les siens par-dessus.
    func autreFichier() {
        let but = prise.but
        eteindre()
        choisir(.fichiers, pour: but)
    }

    /// Les fichiers que l'iPhone vient de rendre. Les ouvrir peut prendre un moment : la lampe s'allume d'abord.
    func recevoirFichiers(_ fichiers: [Data], origine: Papier.Origine) async {
        guard !fichiers.isEmpty else { return }
        lire(fichiers.count)
        let id = prise.id
        var cliches = await appareil.lire(fichiers, sujet, origine: origine)
        // Deux photos d'une même facture n'en font qu'une.
        if origine == .photo, cliches.count > 1 {
            let nettes = cliches.filter { $0.refus == nil }
            // Celles d'un document demandé sont ses pages, même si rien ne le dit dessus.
            let papiers = documentVise(prise.but) == nil || nettes.isEmpty ? Self.regrouper(nettes) : [nettes]
            cliches = await reunir(papiers) + cliches.filter { $0.refus != nil }
        }
        guard estLa(id) else { return }
        await recevoirChoix(cliches)
    }

    private func recevoirChoix(_ cliches: [Cliche]) async {
        if let g = gesteVise, g.genre == .fichier { return await lireFichier(g, cliches) }
        lire(cliches.count)
        await recevoir(cliches)
    }

    /// « Je lis… », sous la lampe.
    func lire(_ combien: Int) {
        if lampe != .prise {
            prise.vus = combien
            eclairer(.prise)
        }
        prise.sujet = sujet
        withAnimation(mouvement(.bref)) { prise.etape = .lit }
    }

    func passer(_ e: Prise.Etape, reussi: Bool = false) {
        withAnimation(mouvement(.glisse)) { prise.etape = e }
        if reussi { reussites += 1 }
    }

    // MARK: Trouver leur place

    /// Des photos, un fichier : tout passe ici. Un papier illisible n'arrête pas les autres.
    func recevoir(_ cliches: [Cliche]) async {
        let lisibles = cliches.filter { $0.refus == nil }
        guard let premier = lisibles.first else {
            if cliches.isEmpty { return viser() }
            return passer(.refus(cliches.first?.refus ?? .vide))
        }
        switch prise.but {
        case .courrier: return await recevoirCourrier(lisibles)
        case .stock: return await lireStock(lisibles)
        case .papier, .geste: break
        }
        if documentVise(prise.but) != nil {
            prise.refaire += cliches.count - lisibles.count
            return await deposer(places(lisibles, prise.but))
        }

        // Un ticket de carte ne vaut pas facture. Seul, on le dit ; dans un lot, il est à reprendre.
        let bons = lisibles.filter { $0.lecture.nature != .ticketCarte }
        prise.refaire += cliches.count - max(1, bons.count)
        guard !bons.isEmpty else {
            enMain = premier
            return passer(.carte(premier.lecture, force: false))
        }
        if let g = gesteVise { return await deposer(bons.map { Piece($0) }, geste: g.id) }

        // Une lettre au milieu des factures n'est pas une dépense : elle part chez la personne qui suit le dossier.
        let lettres = prise.but == .papier(nil) ? bons.filter { $0.lecture.nature == .courrier } : []
        let papiers = bons.filter { !lettres.contains($0) }
        if papiers.isEmpty { return await recevoirCourrier(lettres) }
        if papiers.count == 1, lettres.isEmpty { return await rapprocher(papiers[0]) }
        await deposer(lettres.map { Piece($0, genre: .courrier) } + places(papiers, prise.but))
    }

    /// Le document que le cabinet demande, quand c'est lui qu'il a touché dans sa liste. Il n'y a rien à reconnaître dessus.
    func documentVise(_ but: Prise.But) -> (Fournisseur, Paiement)? {
        guard case .papier(let p?) = but, let vise = fournisseur(de: p), vise.0.nature == .document else { return nil }
        return vise
    }

    /// Chacun trouve son paiement, sans rien demander.
    func places(_ papiers: [Cliche], _ but: Prise.But) -> [Piece] {
        if let (f, p) = documentVise(but) {
            return papiers.map { c in
                var c = c
                // Ni la date ni le montant : sur un Kbis, ce sont ceux d'une naissance et d'un capital.
                c.lecture = Lecture(nature: .document, fournisseur: f.nom)
                return Piece(c, paiement: p.id)
            }
        }
        var liste = mois?.fournisseurs ?? [], pieces: [Piece] = []
        for c in papiers {
            switch Rapprochement.chercher(c.lecture, dans: liste) {
            case .sur(let p), .partiel(let p):
                pieces.append(Piece(c, paiement: p))
                // Deux factures ne vont pas sur le même paiement. Les tickets Z de chaque soir, si : ils font le mois ensemble.
                if !c.lecture.nature.duMois { for i in liste.indices { liste[i].paiements.removeAll { $0.id == p } } }
            case .aConfirmer, .autreMois, .inconnu: pieces.append(Piece(c))
            }
        }
        return pieces
    }

    /// Un seul papier : son paiement se trouve tout seul, ou le client le montre.
    private func rapprocher(_ c: Cliche) async {
        if dejaParti(c) { return passer(.deja) }
        guard let mois else { return await deposer([Piece(c)]) }
        switch Rapprochement.chercher(c.lecture, dans: mois.fournisseurs) {
        case .sur(let p): await deposer([Piece(c, paiement: p)])
        case .aConfirmer(let choix):
            // La ligne qu'il a touchée passe devant.
            let touchee = [ligneTouchee].compactMap { $0 }
            douter(c, Array((touchee + choix.filter { !touchee.contains($0) }).prefix(4)))
        case .autreMois(let choix):
            enMain = c
            passer(.autreMois(c.lecture, choix.first { $0 == ligneTouchee } ?? choix[0]))
        case .partiel(let p):
            // « Je n'ai que ceux de chaque jour » : il l'a déjà dit, on ne le lui redemande pas.
            if prise.parJour { return await deposer([Piece(c, paiement: p)]) }
            enMain = c
            passer(.partiel(c.lecture, p))
        case .inconnu:
            if let touchee = ligneTouchee { return douter(c, [touchee]) }
            enMain = c
            passer(.inconnu(c.lecture))
        }
    }

    /// Exactement le même papier, déjà arrivé ou déjà en route.
    private func dejaParti(_ c: Cliche) -> Bool {
        guard !c.fichier.isEmpty, let envoi = file[Depot(fichier: c.fichier, lecture: c.lecture, societe: societe?.id).empreinte] else { return false }
        return envoi.enCours || envoi.etat == .recu
    }

    private func douter(_ c: Cliche, _ choix: [Paiement.ID]) {
        enMain = c
        passer(.doute(c.lecture, choix))
    }

    /// La ligne qu'il a touchée, si son papier manque toujours.
    private var ligneTouchee: Paiement.ID? {
        guard case .papier(let p?) = prise.but, let (_, paiement) = fournisseur(de: p), paiement.etat == nil else { return nil }
        return p
    }

    /// Le client a montré le bon paiement, ou aucun.
    func trancher(_ paiement: Paiement.ID?) async {
        guard let c = enMain else { return }
        enMain = nil
        withAnimation(mouvement(.bref)) { prise.etape = .lit }
        await deposer([Piece(c, paiement: paiement)])
    }

    private func deposer(_ pieces: [Piece], geste: Geste.ID? = nil) async {
        let id = prise.id, avant = mois?.reste ?? 0, parti = await envoyer(pieces, geste: geste)
        // Fermée entre-temps : c'est parti quand même, il le verra dans sa liste.
        guard estLa(id) else { return }
        prise.refaire += parti.refus.count
        let recus = parti.recus.compactMap { $0.recu.papier?.id }
        guard !recus.isEmpty else { return conclure(parti) }
        if geste == nil {
            // Ce qui avance sur la rampe : un ticket de plus pour le même mois n'en fait pas un nouveau.
            neufs = max(0, avant - (mois?.reste ?? 0))
            passer(.lus(recus), reussi: true)
        } else {
            passer(.bonne(pieces[0].cliche.lecture), reussi: true)
        }
    }

    /// Rien n'est arrivé tout de suite : c'est gardé, refusé, ou déjà envoyé.
    func conclure(_ parti: Parti) {
        if parti.attendent > 0 { return passer(.garde(parti.attendent), reussi: true) }
        if let raison = parti.refus.first { return passer(.refus(raison)) }
        passer(.deja)
    }

    /// « Photo suivante » : le papier suivant de la liste, la facture suivante du même geste, ou le ticket du soir suivant.
    func suivante() {
        let geste = gesteVise?.id, essai = essaiPhoto, morceau = enMorceaux, parJour = prise.parJour
        if morceau != nil, prise.origine == .fichier { return autreFichier() }
        let ligne = morceau.flatMap { m in mois?.fournisseurs.flatMap(\.paiements).first { $0.etat == .recu(papier: m.id) }?.id }
        withAnimation(mouvement(.glisse)) {
            commencer(geste.map { Prise.But.geste($0) } ?? .papier(ligne))
            prise.parJour = parJour || morceau != nil
        }
        if geste != nil { essaiPhoto = max(essaiPhoto, essai + 1) }
        viser()
    }

    func reprendrePhoto() {
        essaiPhoto += 1
        enMain = nil
        if !prise.pile.isEmpty { reserve?.lever(prise.id) }
        withAnimation(mouvement(.glisse)) {
            prise.refaire = 0
            prise.pile = []
            prise.suite = nil
            viser()
        }
    }

    // MARK: Le ticket de carte

    /// « Je n'ai que ça » : on dit d'abord ce qu'on y perd.
    func avertir(_ l: Lecture) { passer(.carte(l, force: true)) }

    /// « Je sais » : le ticket est gardé et la dépense aussi, sans la TVA.
    func accepterTicket(_ l: Lecture) async {
        guard let c = enMain else { return }
        enMain = nil
        withAnimation(mouvement(.bref)) { prise.etape = .lit }
        let id = prise.id, geste = gesteVise?.id
        let parti = await envoyer([Piece(c, paiement: geste == nil ? paiementVise(l) : nil)], geste: geste)
        guard estLa(id) else { return }
        guard !parti.recus.isEmpty else { return conclure(parti) }
        terminerGeste()
        dire(Paroles.pris(collaborateur))
    }

    /// « Demander un double » : le mail est déjà écrit.
    func demanderDouble() async {
        let l = enMain?.lecture, g = gesteVise, paiement = g == nil ? l.flatMap(paiementVise) : nil
        eteindre()
        if let g, g.corps != nil { return await ecrire(g) }
        if let paiement { return await expliquer(paiement, .perdue) }
        guard let l, await services.ecrire(double(l.fournisseur ?? "", l.jour, l.montant)) else { return }
        dire(Paroles.demande(seul: arriveSeul))
    }

    var gesteVise: Geste? { if case .geste(let id) = prise.but { geste(id) } else { nil } }

    private func paiementVise(_ l: Lecture) -> Paiement.ID? {
        if let p = ligneTouchee { return p }
        guard let mois, case .sur(let p) = Rapprochement.chercher(l, dans: mois.fournisseurs) else { return nil }
        return p
    }

    // MARK: Je ne l'ai pas

    func expliquer(_ paiement: Paiement.ID, _ motif: Motif) async {
        guard let (f, p) = fournisseur(de: paiement) else { return }
        switch motif {
        case .dejaEnvoyee: return await retrouver(paiement, f)
        case .ouTrouver: return await montrerOu(p.jour, f)
        case .tousLesJours: return photographier(.papier(paiement), parJour: true)
        default: break
        }
        withAnimation(mouvement(.glisse)) {
            panneau = nil
            repondre(.explique(paiement: paiement, motif: motif))
        }
        if motif == .perdue {
            dire(Paroles.mailPret)
            _ = await services.ecrire(double(f.nom, p.jour, p.montant))
        } else {
            dire(Paroles.merci)
        }
        refermerFicheReglee()
    }

    /// « Me montrer » : la question part toute seule chez le robot. La ligne, elle, attend toujours son papier.
    func montrerOu(_ jour: Jour?, _ f: Fournisseur) async {
        let quel = jour?.mois ?? mois?.mois ?? aujourdhui.mois
        montrer(nil)
        withAnimation(mouvement(.glisse)) { onglet = .questions }
        await demander(Textes.Questions.ouTrouver(f.nature, quel, chez: f.nature == .releve || f.nature == .document ? f.nom : nil))
    }

    private func retrouver(_ paiement: Paiement.ID, _ f: Fournisseur) async {
        guard !cherche else { return }
        let demandee = societe?.id
        cherche = true
        mot = nil
        var rendu: Recherche?
        if reseau { rendu = try? await source.chercher(paiement) }
        guard societe?.id == demandee else { return }
        cherche = false
        // Le cabinet n'a pas répondu : le panneau reste, il peut réessayer ou répondre autre chose.
        guard let r = rendu else { return dire(Paroles.pasParti) }
        withAnimation(mouvement(.glisse)) {
            if panneau == .sansPapier(paiement) { panneau = nil }
            if let ou = r.trouve {
                retrouves[paiement] = ou
                base.mois?.noter(.recu(papier: "retrouve-" + paiement), pour: paiement)
                neufs = 1
                recalculer()
            } else if r.dit == nil {
                repondre(.explique(paiement: paiement, motif: .dejaEnvoyee))
            }
        }
        if r.trouve != nil {
            reussites += 1
            dire(Paroles.trouve(f.nature))
        } else if let dit = r.dit {
            dire(Parole(dit, .yeux(.bas)), pendant: 4.2)
        } else {
            dire(Paroles.pasTrouve(f.nature, collaborateur))
        }
        refermerFicheReglee()
    }

    /// « Changer » : le papier est peut-être là, finalement.
    func changer(_ paiement: Paiement.ID) {
        withAnimation(mouvement(.glisse)) { repondre(.reprend(paiement: paiement)) }
    }

    /// Le mail pour demander un double à un fournisseur.
    private func double(_ fournisseur: String, _ jour: Jour?, _ montant: Montant?) -> Courriel {
        Courriel(a: fournisseur, objet: Textes.SansPapier.objetDouble(jour, societe: societe?.nom ?? ""),
                 corps: Textes.SansPapier.corpsDouble(jour, montant, reponse: societe?.adressePapiers ?? "", signature: signature))
    }

    var signature: String { Textes.Bilan.signature(accueil?.personne.entier ?? "", societe?.nom ?? "") }

    // MARK: Le reste du mois

    func repondre(question choix: String?) {
        guard let q = mois?.question else { return }
        withAnimation(mouvement(.glisse)) { repondre(.question(id: q.id, choix: choix)) }
        if choix != nil { dire(Paroles.merci) }
    }

    func confier(_ p: Proposition.ID, _ oui: Bool) {
        withAnimation(mouvement(.bref)) { repondre(.confie(proposition: p, oui: oui)) }
    }

    func garderRappel(_ r: Rappel) {
        rappel = r
        montrer(nil)
        // Il vient de le demander : c'est le moment où l'iPhone peut lui poser la question.
        poserRappel(choisi: true)
        repondre(.rappel(quand: r))
        dire(Paroles.rappelGarde(r))
    }

    // MARK: Autrement

    func copierAdresse() {
        services.copier(societe?.adressePapiers ?? "")
        montrer(nil)
        dire(Paroles.adresseCopiee, pendant: 4.2)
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
