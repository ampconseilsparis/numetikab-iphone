import Foundation
import Noyau
import SwiftUI

/// Un papier qui s'en va. Il est déjà rangé, et pendant quelques secondes il peut encore revenir.
struct Partance: Hashable, Identifiable {
    var id = UUID()
    /// Ce qui attend dans la file d'envoi. Vide : le cabinet l'avait déjà.
    var envois: [Envoi.ID] = []
    /// Ses photos, pour lui ajouter une page.
    var photos: [Prise.Photo] = []
    var but = Prise.But.papier(nil)
    /// Le fournisseur dont il montrait toutes les factures.
    var chez: String?
    /// Ce qui a été lu dessus, papier par papier.
    var cliches: [Cliche] = []
    var ou = Pochette.achats
    /// Le cabinet l'avait déjà : rien ne part.
    var deja = false
    /// Le même papier, mais une autre photo : il peut quand même la renvoyer.
    var renvoyable = false
    /// Il n'était pas dans la liste : le cabinet s'en occupe.
    var inconnu = false

    var lecture: Lecture? { cliches.last?.lecture }
}

/// Le papier qu'il vient de montrer : il se pose au milieu, ce qui a été lu s'allume, puis il file dans sa pochette.
struct Envol: Hashable, Identifiable {
    var id = UUID()
    var cliche: Cliche
    var ou: Pochette
}

/// L'appareil photo qui s'allume tout seul, et les papiers qui partent tout seuls.
extension Espace {
    // MARK: Allumé, éteint

    /// L'accueil est à l'écran et rien ne le cache.
    var regarde: Bool {
        porte == .ouverte && vue == .photo && !dehors && lampe == nil && panneau == nil && selecteur == nil && (prise.ouverte || prise.etape == .coupe)
    }

    /// Allume l'appareil quand l'accueil est à l'écran, l'éteint dès qu'il ne l'est plus. La vue l'appelle à chaque changement.
    func veiller() {
        guard regarde else { return poserAppareil() }
        if taches[.viseur] == nil { viser() }
    }

    func poserAppareil() {
        // La photo se prend : il s'éteindra juste après.
        guard !capte, allume || taches[.viseur] != nil else { return }
        allume = false
        taches[.viseur]?.cancel()
        taches[.viseur] = nil
        compter(false)
        if prise.etape == .net { prise.etape = .vise }
        prise.vus = 0
        appareil.fermer()
    }

    // MARK: Ranger

    /// Chaque papier part tout seul dès qu'il est rangé. « Annuler » le rattrape tant qu'il n'est pas parti.
    /// `deja` : le cabinet a le même, d'une autre photo. Rien ne part, sauf s'il touche « Renvoyer ».
    func deposer(_ pieces: [Piece], geste: Geste.ID? = nil, inconnu: Bool = false, deja: Bool = false) async {
        guard let premiere = pieces.first else { return suivante() }
        let id = prise.id, but = prise.but, chez = prise.chez, photos = prise.tenues, garde = deja ? Garde() : garder(pieces, geste: geste, dans: delai)
        // La réserve l'a : ses photos n'ont plus à attendre.
        prise.tenues = []
        garderPile()
        if !garde.envois.isEmpty { retenirPages(photos) }
        if let raison = garde.refus.first {
            if garde.envois.isEmpty { return passer(.refus(raison)) }
            dire(Paroles.refuse(raison), pendant: 4.2)
        }

        let p = Partance(envois: garde.envois, photos: photos, but: but, chez: chez, cliches: pieces.map(\.cliche), ou: Pochette(premiere.cliche.lecture.nature),
                         deja: garde.envois.isEmpty, renvoyable: deja, inconnu: inconnu)
        if !p.deja { reussites += 1 }
        withAnimation(mouvement(.glisse)) {
            partance = p
            if vue == .photo { envol = Envol(cliche: premiere.cliche, ou: p.ou) }
            promis.removeAll { !manque($0) }
        }
        await lancer(p)
        guard estLa(id) else { return }
        suivante()
    }

    /// Tout de suite, ou après le temps qu'il a pour changer d'avis.
    private func lancer(_ p: Partance) async {
        montrerPartance(p.id)
        if delai > 0 { return programmer() }
        guard let raison = await porter(p.envois).refus.first else { return }
        withAnimation(mouvement(.glisse)) {
            partance = nil
            envol = nil
        }
        dire(Paroles.refuse(raison), pendant: 4.2)
    }

    /// « Renvoyer » : le cabinet a déjà le même, et il tient à celui-ci.
    func renvoyer() async {
        guard var p = partance, p.renvoyable else { return }
        let garde = garder(p.cliches.map { Piece($0) }, dans: delai)
        if let raison = garde.refus.first { return dire(Paroles.refuse(raison), pendant: 4.2) }
        retenirPages(p.photos)
        (p.envois, p.deja, p.renvoyable) = (garde.envois, garde.envois.isEmpty, false)
        if !p.deja { reussites += 1 }
        withAnimation(mouvement(.glisse)) { partance = p }
        await lancer(p)
    }

    /// La pastille reste le temps de la lire.
    private func montrerPartance(_ id: UUID) {
        taches[.partance]?.cancel()
        guard !fige else { return }
        taches[.partance] = Task {
            // Un peu avant l'envoi : « Annuler » ne se touche jamais trop tard.
            try? await Task.sleep(for: .seconds(max(2.5, delai - 0.3)))
            guard !Task.isCancelled, partance?.id == id else { return }
            withAnimation(mouvement(.glisse)) { partance = nil }
            if !prise.retient { proposerRappel() }
        }
    }

    /// Il peut encore revenir : rien n'est parti.
    var rattrapable: Bool { partance.map(attend) ?? false }

    private func attend(_ p: Partance) -> Bool {
        !p.envois.isEmpty && p.envois.allSatisfy { file[$0].map { $0.etat == .attend && $0.essais == 0 } ?? false }
    }

    /// « Annuler » : il n'est pas parti, et sa ligne revient dans la liste.
    func annulerDepart() {
        guard let p = partance, retenir(p) else { return }
        withAnimation(mouvement(.glisse)) {
            partance = nil
            envol = nil
        }
        dire(Paroles.efface)
    }

    /// « Page 2 » : il revient, et la prochaine photo est sa suite.
    func ajouterPage() {
        guard let p = partance, !p.photos.isEmpty, retenir(p) else { return }
        rendre(p, suite: true)
        aller(.photo)
    }

    /// La photo suivante continuait celui qui partait : ils ne font qu'un.
    func rendre(_ p: Partance, suite: Bool) {
        withAnimation(mouvement(.glisse)) {
            partance = nil
            envol = nil
            prise.but = p.but
            prise.chez = p.chez
            prise.close = false
            if prise.pile.isEmpty {
                prise.suite = suite ? true : nil
            } else {
                prise.pile[0].suite = suite
                prise.pile[0].choisie = true
            }
            prise.pile.insert(contentsOf: p.photos, at: 0)
        }
        garderPile()
        juger()
    }

    /// Le reprend dans la file d'envoi. Faux s'il est déjà parti.
    func retenir(_ p: Partance) -> Bool {
        guard attend(p) else { return false }
        taches[.partance]?.cancel()
        for id in p.envois {
            file.oublier(id)
            lacher(id)
        }
        oublierPages(p.photos)
        withAnimation(mouvement(.glisse)) { recalculer() }
        return true
    }

    /// Ce geste de l'année est réglé : en revenant, il retrouve la route.
    func refermer(geste id: Geste.ID) {
        guard let g = geste(id), let etat = g.etat, etat != .demande else { return }
        for p in Pochette.allCases { chemins[p]?.removeAll { $0 == .geste(id) } }
        refermer(chez: g.clef)
    }

    /// Plus rien à montrer chez ce fournisseur : en revenant, il retrouve la liste. `demandee` : il a retrouvé une facture déjà demandée, il en a peut-être d'autres.
    private func refermer(chez clef: String, demandee: Bool = false) {
        guard chez(clef).map({ $0.manquent == 0 && (!demandee || $0.demandees == 0) }) ?? true else { return }
        for p in Pochette.allCases { chemins[p]?.removeAll { $0 == .fournisseur(clef) } }
    }

    /// Ce papier est rangé : l'appareil attend le suivant, ou l'écran d'où il venait revient.
    func suivante(vite: Bool = false) {
        // Plusieurs factures du même fournisseur, ou un ticket Z par soir : la suite se prend dans la foulée.
        let vise = gesteVise, clef = clefVisee, dUnCoup = prise.chez != nil && vue == .photo && prise.origine == .photo && !vises.isEmpty
        let encore = prise.parJour || dUnCoup || vise.map { !$0.suffitDUn && $0.etat == nil && $0.aTrouver > 0 } ?? false
        var demandee = false
        if case .papier(let p?) = prise.but { demandee = achats.first { $0.id == p }?.demande ?? false }
        enMain = nil
        withAnimation(mouvement(.glisse)) {
            // Il est peut-être déjà en train de prendre le suivant : on ne le dérange pas.
            if !prise.ouverte {
                prise.sujet = nil
                prise.vus = 0
                prise.etape = .vise
            }
            if !encore, !prise.retient {
                prise.but = .papier(nil)
                prise.chez = nil
                prise.origine = .photo
                if let vise { refermer(geste: vise.id) }
                if let clef { refermer(chez: clef, demandee: demandee) }
            }
        }
        juger()
        essaiPhoto = gesteVise.map { ($0.recus ?? 0) + ($0.enRoute ?? 0) } ?? 0
        guard !encore, !prise.retient, let ou = prise.retour else { return veiller() }
        prise.retour = nil
        taches[.retour]?.cancel()
        if vite || fige { return passer(a: ou) }
        veiller()
        // Le temps de voir son papier partir, il retrouve la ligne qu'il avait touchée.
        taches[.retour] = Task {
            try? await Task.sleep(for: .seconds(delai > 0 ? 1.5 : 0))
            guard !Task.isCancelled, vue == .photo, lampe == nil, panneau == nil else { return }
            passer(a: ou)
        }
    }
}
