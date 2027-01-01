import Foundation
import Noyau
import SwiftUI

/// Envoyer un papier, ou dire pourquoi on ne l'a pas.
extension Espace {
    // MARK: Montrer un papier

    /// Montrer ce papier-là, ou n'importe lequel. Il revient ensuite d'où il était.
    /// `parJour` : il vient de dire qu'il a un ticket Z par soir. `chez` : toutes celles d'un fournisseur, l'une après l'autre.
    func photographier(_ but: Prise.But, parJour: Bool = false, chez: String? = nil) {
        let ou = vue == .photo ? prise.retour : vue
        commencer(but)
        prise.parJour = parJour
        prise.chez = chez
        prise.retour = ou
        passer(a: .photo)
    }

    /// Une nouvelle prise. Ce qui attendait encore une page ou une réponse part tel quel.
    private func commencer(_ but: Prise.But) {
        laisser()
        taches[.viseur]?.cancel()
        taches[.viseur] = nil
        taches[.retour]?.cancel()
        prise = Prise(but: but)
        enMain = nil
        // Plusieurs factures pour un même geste : dans la démonstration, la suivante est une autre.
        essaiPhoto = gesteVise.map { ($0.recus ?? 0) + ($0.enRoute ?? 0) } ?? 0
    }

    /// Cette prise est-elle encore la sienne ? Il a pu en commencer une autre.
    func estLa(_ id: UUID) -> Bool { prise.id == id }

    func viser() {
        taches[.viseur]?.cancel()
        taches[.viseur] = nil
        compter(false)
        prise.etape = .vise
        prise.vus = 0
        prise.sujet = nil
        guard regarde else { return poserAppareil() }
        let id = prise.id
        allume = true
        taches[.viseur] = Task {
            let ouvert = await appareil.ouvrir()
            guard !Task.isCancelled, estLa(id), regarde else {
                // Parti pendant que l'appareil s'allumait : il ne reste pas allumé.
                if !regarde { poserAppareil() }
                return
            }
            guard ouvert else {
                prise.etape = .coupe
                return
            }
            // Le papier d'avant est encore devant lui : il faut qu'un autre arrive.
            var declic = DeclicSeul(premier: !prise.dejaPris)
            for await vus in appareil.voir(sujet) {
                guard !Task.isCancelled, estLa(id), prise.etape == .vise || prise.etape == .net else { return }
                let nouveau = declic.voir(vus.nets, a: ProcessInfo.processInfo.systemUptime)
                withAnimation(mouvement(.bref)) {
                    prise.vus = vus.nets
                    prise.etape = vus.nets > 0 ? .net : .vise
                    prise.nouveau = nouveau
                    prise.reconnus = vus.reconnus
                }
                juger()
            }
        }
    }

    /// Le papier qui ne bouge plus, sous l'appareil.
    enum Devant { case rien, encoreLui, seLit, partSeul, attendQuIlAppuie }

    var devantLui: Devant {
        guard prise.etape == .net else { return .rien }
        guard appareil.seul else { return .seLit }
        guard prise.nouveau else { return .encoreLui }
        // Une page qu'il attend, un document demandé : rien à y reconnaître. Sinon, c'est peut-être un livre.
        guard deComptes, !laSuite else { return .partSeul }
        return prise.reconnus.map { $0 ? .partSeul : .attendQuIlAppuie } ?? .seLit
    }

    /// La photo doit-elle partir toute seule ? À redemander quand la page d'avant est lue : celle-ci est peut-être sa suite.
    func juger() {
        let oui = devantLui == .partSeul
        if prise.compte != oui { compter(oui) }
    }

    /// Le papier ne bouge plus : l'anneau se remplit, puis la photo part. S'il bouge, tout s'arrête.
    func compter(_ oui: Bool) {
        taches[.declic]?.cancel()
        if prise.compte != oui { withAnimation(mouvement(.bref)) { prise.compte = oui } }
        guard oui, !fige else { return }
        let id = prise.id
        taches[.declic] = Task {
            try? await Task.sleep(for: .seconds(DeclicSeul.compte))
            guard !Task.isCancelled, estLa(id), prise.compte, prise.etape == .net else { return }
            // Dans une tâche à elle : celle-ci s'arrête dès que l'appareil vise la photo suivante.
            Task { await declencher(seul: true) }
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
        // Ceux qu'il vient de promettre d'abord : c'est ce que la carte lui demande.
        case .papier(nil):
            let touches = vises
            quoi = .papiers(touches + attendus.filter { !touches.contains($0) })
        case .geste(let g):
            quoi = .geste(g)
            if let g = geste(g) { connus = [g.nom, g.destinataire].compactMap { $0 } }
        case .courrier: quoi = .courrier
        case .stock: quoi = .stock
        }
        return devant(quoi, connus: connus)
    }

    /// Les noms à reconnaître sur un papier. « Kbis » n'en est pas un : il s'écrit aussi en bas d'une facture.
    var nomsConnus: [String] {
        var vus: Set<String> = []
        return dus.filter { $0.nature != .document }.map(\.nom).filter { vus.insert($0).inserted }
    }

    /// `seul` : le papier ne bougeait plus, il n'a pas eu à appuyer.
    func declencher(seul: Bool = false) async {
        guard regarde, !capte, prise.etape == .net || prise.etape == .vise else { return }
        taches[.viseur]?.cancel()
        compter(false)
        await empiler(seule: seul)
    }

    /// Choisir dans l'iPhone, au lieu de photographier.
    func choisir(_ quoi: Selecteur, pour but: Prise.But, chez: String? = nil) {
        let ou = vue == .photo ? prise.retour : nil, avant = prise.but, chezAvant = prise.chez
        commencer(but)
        prise.chez = chez
        prise.retour = ou
        prise.avant = vue == .photo ? avant : .papier(nil)
        prise.chezAvant = vue == .photo ? chezAvant : nil
        prise.origine = quoi == .photos ? .photo : .fichier
        guard let deja = appareil.echantillon(sujet, origine: prise.origine) else {
            selecteur = quoi
            return montrer(nil)
        }
        prise.etape = .lit
        montrer(nil)
        Task { await recevoirChoix(deja) }
    }

    /// Il a refermé la liste sans rien choisir : tout redevient comme avant.
    func renoncerChoix() {
        guard selecteur == nil, prise.repose, let avant = prise.avant else { return }
        let retour = prise.retour, chez = prise.chezAvant
        prise = Prise(but: avant)
        prise.chez = chez
        prise.retour = retour
        veiller()
    }

    /// Un autre fichier, à la place de celui-ci.
    func autreFichier() { choisir(.fichiers, pour: prise.but, chez: prise.chez) }

    /// Les fichiers que l'iPhone vient de rendre. Les ouvrir peut prendre un moment : il voit que je les lis.
    func recevoirFichiers(_ fichiers: [Data], origine: Papier.Origine) async {
        guard !fichiers.isEmpty else { return }
        lire(fichiers.count)
        let id = prise.id, but = prise.but, clef = clefVisee, chez = societe?.id
        var cliches = await appareil.lire(fichiers, sujet, origine: origine)
        // Deux photos d'une même facture n'en font qu'une.
        if origine == .photo, cliches.count > 1 {
            let nettes = cliches.filter { $0.refus == nil }
            // Celles d'un document demandé sont ses pages, même si rien ne le dit dessus.
            let papiers = documentVise(prise.but) == nil || nettes.isEmpty ? Self.regrouper(nettes) : [nettes]
            cliches = await reunir(papiers) + cliches.filter { $0.refus != nil }
        }
        // Il est parti ailleurs pendant la lecture : ce qu'il a choisi part quand même.
        guard estLa(id) else { return await confier(cliches, but, de: clef, chez: chez) }
        await recevoirChoix(cliches)
    }

    private func recevoirChoix(_ cliches: [Cliche]) async {
        // Un fichier pour toute l'année d'un fournisseur : un relevé, un échéancier, ses factures réunies. Le cabinet l'ouvre et range.
        if let g = gesteVise, !g.unParUn, g.genre == .fichier || (g.genre == .mail && prise.origine == .fichier) { return await lireFichier(g, cliches) }
        lire(cliches.count)
        await recevoir(cliches)
    }

    /// « Je lis… »
    func lire(_ combien: Int) {
        poserAppareil()
        prise.vus = combien
        prise.sujet = sujet
        withAnimation(mouvement(.bref)) { prise.etape = .lit }
    }

    /// Une question se pose par-dessus l'écran où il est. L'appareil photo attend sa réponse.
    func passer(_ e: Prise.Etape) {
        withAnimation(mouvement(.glisse)) { prise.etape = e }
        if e.demande { mot = nil }
        veiller()
    }

    // MARK: Trouver leur place

    /// Des photos, un fichier : tout passe ici. Un papier illisible n'arrête pas les autres.
    func recevoir(_ cliches: [Cliche]) async {
        let lisibles = cliches.filter { $0.refus == nil }
        guard let premier = lisibles.first else {
            if cliches.isEmpty { return suivante() }
            return passer(.refus(cliches.first?.refus ?? .vide))
        }
        switch prise.but {
        case .courrier: return await recevoirCourrier(lisibles)
        case .stock: return await lireStock(lisibles)
        case .papier, .geste: break
        }
        if cliches.count > lisibles.count, prise.origine == .fichier { dire(Paroles.presque(lisibles.count), pendant: 4.2) }
        if documentVise(prise.but) != nil { return await deposer(places(lisibles, prise.but)) }

        // Un ticket de carte ne vaut pas facture. Seul, on le dit ; dans un lot, il est à reprendre.
        let bons = lisibles.filter { $0.lecture.nature != .ticketCarte }
        guard !bons.isEmpty else {
            enMain = premier
            return passer(.carte(premier.lecture, force: false))
        }
        // Un relevé, un échéancier : cette photo répond pour toute l'année.
        if let g = gesteVise { return await deposer(bons.map { Piece($0, genre: g.suffitDUn ? .annee : .papier) }, geste: g.id) }

        // Une lettre au milieu des factures n'est pas une dépense : elle part chez la personne qui suit le dossier. L'avis de CFE que le cabinet
        // demande n'en est pas une : il répond à sa demande.
        let lettres = prise.but == .papier(nil) ? bons.filter { $0.lecture.nature == .courrier && !demande($0.lecture) } : []
        let papiers = bons.filter { !lettres.contains($0) }
        if papiers.isEmpty { return await recevoirCourrier(lettres) }
        if papiers.count == 1, lettres.isEmpty { return await rapprocher(papiers[0]) }
        await deposer(places(papiers, prise.but, chez: clefVisee) + lettres.map { Piece($0, genre: .courrier) })
    }

    /// Le document que le cabinet demande, quand c'est lui qu'il a touché dans sa liste. Il n'y a rien à reconnaître dessus.
    func documentVise(_ but: Prise.But) -> (Fournisseur, Paiement)? {
        guard case .papier(let p?) = but, let vise = fournisseur(de: p), vise.0.nature == .document else { return nil }
        return vise
    }

    /// Ce document est dans la liste de ce que le cabinet demande.
    private func demande(_ l: Lecture) -> Bool {
        guard case .sur(let p) = Rapprochement.chercher(l, dans: dus) else { return false }
        return fournisseur(de: p)?.0.nature == .document
    }

    /// Un papier et le paiement qu'il explique. Un document prend le nom de ce que le cabinet demande, et rien d'autre : sur un Kbis, la date et la somme
    /// sont celles d'une naissance et d'un capital.
    private func piece(_ c: Cliche, _ p: Paiement.ID) -> Piece {
        guard let f = fournisseur(de: p)?.0, f.nature == .document else { return Piece(c, paiement: p) }
        var c = c
        c.lecture = Lecture(nature: .document, fournisseur: f.nom)
        return Piece(c, paiement: p)
    }

    /// Le fournisseur dont il montre la facture : toute sa page, ou la ligne qu'il a touchée.
    var clefVisee: String? {
        guard case .papier(let p?) = prise.but else { return prise.chez }
        return fournisseur(de: p).flatMap { $0.0.nature.estAchat ? $0.0.clef : nil }
    }

    /// Le nom écrit sur la facture n'est pas toujours celui de la banque. Chez le fournisseur qu'il a touché, la somme et le jour suffisent.
    func trouver(_ l: Lecture, dans liste: [Fournisseur], chez clef: String?) -> Rapprochement {
        let r = Rapprochement.chercher(l, dans: liste)
        if case .sur = r { return r }
        // Sans somme lue, une ligne touchée reste celle qu'on lui montre.
        guard let clef, l.montant != nil || prise.chez != nil else { return r }
        let siens = liste.filter { $0.nature.estAchat && $0.clef == clef }
        guard let nom = siens.first?.nom else { return r }
        var sien = l
        sien.fournisseur = nom
        let chezLui = Rapprochement.chercher(sien, dans: siens)
        if case .inconnu = chezLui { return r }
        return chezLui
    }

    /// Chacun trouve son paiement, sans rien demander.
    func places(_ papiers: [Cliche], _ but: Prise.But, chez clef: String? = nil) -> [Piece] {
        if let (_, p) = documentVise(but) { return papiers.map { piece($0, p.id) } }
        var liste = dus, pieces: [Piece] = []
        for c in papiers {
            // Celle que le cabinet a déjà ne prend pas la place d'une autre.
            if Rapprochement.deja(c.lecture, parmi: self.papiers, dans: liste) {
                pieces.append(Piece(c))
                continue
            }
            switch trouver(c.lecture, dans: liste, chez: clef) {
            case .sur(let p), .partiel(let p):
                pieces.append(piece(c, p))
                // Deux factures ne vont pas sur le même paiement. Les tickets Z de chaque soir, si : ils font le mois ensemble.
                if !c.lecture.nature.duMois { for i in liste.indices { liste[i].paiements.removeAll { $0.id == p } } }
            case .aConfirmer, .autreMois, .inconnu: pieces.append(Piece(c))
            }
        }
        return pieces
    }

    /// Un seul papier : son paiement se trouve tout seul, ou le client le montre.
    private func rapprocher(_ c: Cliche) async {
        guard mois != nil || bilan != nil, !dejaParti(c) else { return await deposer([Piece(c)]) }
        if Rapprochement.deja(c.lecture, parmi: papiers, dans: dus) { return await deposer([Piece(c)], deja: true) }
        let touches = vises
        switch trouver(c.lecture, dans: dus, chez: clefVisee) {
        case .sur(let p): await deposer([piece(c, p)])
        case .aConfirmer(let choix):
            // Les lignes qu'il a touchées passent devant.
            let devant = touches.filter(choix.contains)
            douter(c, Array((devant + choix.filter { !devant.contains($0) }).prefix(4)))
        case .autreMois(let choix):
            enMain = c
            passer(.autreMois(c.lecture, choix.first(where: touches.contains) ?? choix[0]))
        case .partiel(let p):
            // « Je n'ai que ceux de chaque jour » : il l'a déjà dit, on ne le lui redemande pas.
            if prise.parJour { return await deposer([Piece(c, paiement: p)]) }
            enMain = c
            passer(.partiel(c.lecture, p))
        case .inconnu:
            // Il a montré la ligne : on lui demande si c'est bien elle. Sinon, on le prend quand même.
            if !touches.isEmpty, prise.chez == nil || touches.count <= 4 { return douter(c, Array(touches.prefix(4))) }
            await deposer([Piece(c)], inconnu: true)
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

    /// Le client a montré le bon paiement, ou aucun.
    func trancher(_ paiement: Paiement.ID?) async {
        guard let c = enMain else { return }
        enMain = nil
        withAnimation(mouvement(.bref)) { prise.etape = .lit }
        await deposer([Piece(c, paiement: paiement)], inconnu: paiement == nil)
        await avancer()
    }

    /// Rien n'est parti : on dit pourquoi, ou que c'est gardé.
    func conclure(_ parti: Parti) {
        if let raison = parti.refus.first { return passer(.refus(raison)) }
        suivante()
        dire(parti.attendent > 0 ? Paroles.garde(parti.attendent, reseau: reseau) : Paroles.dejaRecue, pendant: 4.2)
    }

    /// Ce papier ne va pas : il en montre un autre, ou en choisit un autre.
    func reprendrePhoto() {
        essaiPhoto += 1
        enMain = nil
        prise.tenues = []
        garderPile()
        guard prise.origine == .photo else { return autreFichier() }
        withAnimation(mouvement(.glisse)) {
            prise.refaire = 0
            viser()
        }
        Task { await avancer() }
    }

    /// La croix d'une question : ce papier n'est pas gardé, et il retrouve l'écran d'où il venait.
    func renoncer() {
        enMain = nil
        prise.tenues = []
        garderPile()
        suivante(vite: true)
        Task { await avancer() }
    }

    // MARK: Le ticket de carte

    /// « Je n'ai que ça » : on dit d'abord ce qu'on y perd.
    func avertir(_ l: Lecture) { passer(.carte(l, force: true)) }

    /// « Je sais » : le ticket est gardé et la dépense aussi, sans la TVA.
    func accepterTicket(_ l: Lecture) async {
        guard let c = enMain else { return }
        enMain = nil
        withAnimation(mouvement(.bref)) { prise.etape = .lit }
        let geste = gesteVise?.id
        await deposer([Piece(c, paiement: geste == nil ? paiementVise(l) : nil)], geste: geste)
        await avancer()
    }

    /// « Demander un double » : le mail est déjà écrit.
    func demanderDouble() async {
        let l = enMain?.lecture, g = gesteVise, paiement = g == nil ? l.flatMap(paiementVise) : nil
        renoncer()
        if let g, g.corps != nil { return await ecrire(g) }
        if let paiement { return await expliquer(paiement, .perdue) }
        guard let l, await services.ecrire(double(l.fournisseur ?? "", l.jour, l.montant)) else { return }
        dire(Paroles.demande(seul: arriveSeul))
    }

    var gesteVise: Geste? { if case .geste(let id) = prise.but { geste(id) } else { nil } }

    private func paiementVise(_ l: Lecture) -> Paiement.ID? {
        if vises.count == 1 { return vises[0] }
        guard case .sur(let p) = trouver(l, dans: dus, chez: clefVisee) else { return nil }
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
            dos = nil
            repondre(.explique(paiement: paiement, motif: motif))
        }
        veiller()
        if motif == .perdue {
            dire(Paroles.mailPret)
            _ = await services.ecrire(double(f.nom, p.jour, p.montant))
        } else {
            dire(Paroles.merci)
        }
    }

    /// « Me montrer » : la question part toute seule chez le robot. La ligne, elle, attend toujours son papier.
    func montrerOu(_ jour: Jour?, _ f: Fournisseur) async {
        let quel = jour?.mois ?? mois?.mois ?? aujourdhui.mois
        allerParler()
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
            dos = nil
            if let ou = r.trouve {
                retrouves[paiement] = ou
                base.noter(.recu(papier: "retrouve-" + paiement), pour: paiement)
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
}
