import Foundation
import Noyau
import SwiftUI

/// Plusieurs photos avant d'envoyer : les pages d'une même facture, ou les factures d'une rafale.
extension Espace {
    // MARK: Choisir

    /// Ce qui se choisit au-dessus du déclencheur. Une fois la première photo prise, plus rien.
    var cadences: [Cadence] {
        guard prise.pile.isEmpty, prise.but != .stock else { return [] }
        var toutes = [Cadence.une]
        if natureVisee != .ticketZ { toutes.append(.pages) }
        if peutEnchainer { toutes.append(.rafale) }
        return toutes.count > 1 ? toutes : []
    }

    private var peutEnchainer: Bool {
        if case .papier = prise.but, mois == nil { return true }
        // Un ticket Z par soir : il y en a toujours plusieurs. Un relevé, lui, est seul dans son mois.
        return natureVisee == .ticketZ || (natureVisee != .releve && aPrendreEncore > 1)
    }

    func choisir(_ cadence: Cadence) {
        guard prise.cadence != cadence, prise.etape == .vise || prise.etape == .net else { return }
        withAnimation(mouvement(.bref)) {
            prise.cadence = cadence
            viser()
        }
    }

    // MARK: Prendre

    /// La photo va sur la pile, et l'appareil est déjà prêt pour la suivante. Il ne s'arrête jamais pour lire.
    func empiler(_ sujet: Sujet) async {
        let id = prise.id, reprise = prise.refaire > 0
        prise.sujet = sujet
        withAnimation(mouvement(.bref)) { prise.etape = .prend }
        let instantane = await appareil.enchainer(sujet)
        guard estLa(id) else { return }
        guard let instantane else {
            ratees += 1
            dire(Paroles.refuse(.illisible))
            return viser()
        }
        let photo = Prise.Photo(apercu: instantane.apercu, reprise: reprise)
        withAnimation(mouvement(.glisse)) {
            prise.pile.append(photo)
            declics += 1
            // Il a pu toucher la croix pendant le déclic : la photo compte quand même.
            if prise.etape == .prend { viser() }
        }
        lectures[photo.id] = Task {
            let lus = await instantane.lecture.value
            noter(lus, sur: photo.id)
            lectures[photo.id] = nil
            if estLa(id) { await finirSiComplet() }
            return lus.filter { $0.refus == nil }
        }
    }

    /// La photo est lue. Floue, elle quitte la pile, et on le dit tant qu'il a encore le papier sous la main.
    private func noter(_ lus: [Cliche], sur photo: UUID) {
        guard let i = prise.pile.firstIndex(where: { $0.id == photo }) else { return }
        let nets = lus.filter { $0.refus == nil }
        withAnimation(mouvement(.glisse)) {
            if prise.pile[i].reprise { prise.refaire = max(0, prise.refaire - 1) }
            prise.refaire += max(1, lus.count) - nets.count
            if let premier = nets.first {
                prise.pile[i].cliches = nets
                prise.pile[i].apercu = premier
            } else {
                prise.pile.remove(at: i)
                ratees += 1
            }
        }
        garderPile()
    }

    /// Ce qu'il manque encore au papier, d'après les pages déjà prises.
    var reste: Reste { Reste(apres: prise.pile.flatMap(\.cliches).map(\.lecture.folio)) }

    /// Les trois pages de « Page 1 sur 3 » sont là : rien à toucher.
    private func finirSiComplet() async {
        guard prise.cadence == .pages, reste == .complet, lectures.isEmpty else { return }
        let id = prise.id, combien = prise.pile.count
        await patienter(0.9)
        guard estLa(id), prise.etape == .vise || prise.etape == .net, prise.pile.count == combien else { return }
        await terminer()
    }

    // MARK: « Page 1 sur 3 »

    /// La photo seule qu'il vient de prendre n'est que le début d'un papier : la voici.
    func premierePage(_ cliches: [Cliche]) -> Cliche? {
        guard cliches.count == 1, let c = cliches.first, c.refus == nil, c.lecture.nature != .ticketCarte, prise.but != .stock else { return nil }
        let reste = Reste(apres: [c.lecture.folio])
        guard reste.attend else { return nil }
        // Il manque seulement le mot « Total » : si son paiement se trouve quand même, on ne demande rien.
        if reste == .total, case .sur = Rapprochement.chercher(c.lecture, dans: mois?.fournisseurs ?? []) { return nil }
        return c
    }

    func continuer(_ page: Cliche) {
        withAnimation(mouvement(.glisse)) {
            prise.cadence = .pages
            prise.pile = [Prise.Photo(apercu: page, cliches: [page])]
            declics += 1
            viser()
        }
        garderPile()
    }

    // MARK: Terminer

    /// « Terminer », ou la dernière page annoncée vient d'arriver : tout part d'un coup.
    func terminer() async {
        guard !prise.pile.isEmpty, !trie else { return }
        trie = true
        defer { trie = false }
        taches[.viseur]?.cancel()
        appareil.fermer()
        let id = prise.id, but = prise.but, cadence = prise.cadence, chez = societe?.id
        let photos = prise.pile.map { (cliches: $0.cliches, lecture: lectures[$0.id]) }
        prise.sujet = sujet
        passer(.lit)
        var cliches: [Cliche] = []
        for p in photos {
            // Les dernières se lisent encore.
            let lus = if let lecture = p.lecture { await lecture.value } else { p.cliches }
            cliches.append(contentsOf: lus)
        }
        guard !cliches.isEmpty else {
            if estLa(id) { viser() }
            return
        }
        let papiers = await reunir(cliches, cadence)
        if estLa(id) { return await recevoir(papiers) }
        // Il a refermé avant la fin : tout part quand même, sans rien lui demander. Une autre société est ouverte : ses photos l'attendent chez la sienne.
        guard societe?.id == chez else { return }
        switch but {
        case .geste(let g): _ = await envoyer(papiers.map { Piece($0) }, geste: g)
        case .courrier: _ = await envoyer(papiers.map { Piece($0, genre: .courrier) })
        case .papier, .stock: _ = await envoyer(places(papiers))
        }
        reserve?.lever(id)
    }

    /// Les pages d'un même papier se retrouvent. En rafale, ce sont elles qui le disent.
    func reunir(_ cliches: [Cliche], _ cadence: Cadence) async -> [Cliche] {
        var papiers: [[Cliche]] = []
        for c in cliches {
            if let avant = papiers.last?.last, cadence == .pages || c.lecture.suit(avant.lecture) {
                papiers[papiers.count - 1].append(c)
            } else {
                papiers.append([c])
            }
        }
        let connus = sujet.connus
        var reunis: [Cliche] = []
        for pages in papiers { reunis.append(await Assemblage.reunir(pages, connus: connus)) }
        return reunis
    }

    // MARK: Rien ne se perd

    /// Il a quelque chose sous la lampe qui n'est pas encore parti.
    var retient: Bool { lampe == .prise && (enMain != nil || (!prise.pile.isEmpty && (prise.ouverte || prise.etape == .enMain))) }

    /// La croix. Ce qu'il a déjà pris ne se jette pas sans qu'il le dise.
    func quitter() {
        guard lampe == .prise, !prise.pile.isEmpty else { return eteindre() }
        if prise.ouverte { return tenirPile() }
        let combien = prise.etape == .enMain ? prise.pile.count : 0
        eteindre()
        if combien > 0 { dire(Paroles.jeLesGarde(combien)) }
    }

    /// L'appareil s'éteint, les photos restent : les envoyer, en prendre d'autres, ou les effacer.
    func tenirPile() {
        taches[.viseur]?.cancel()
        appareil.fermer()
        passer(.enMain)
    }

    func continuerPile() { withAnimation(mouvement(.glisse)) { viser() } }

    func effacerPile() {
        reserve?.lever(prise.id)
        eteindre()
        prise.pile = []
        dire(Paroles.efface)
    }

    /// Sur l'iPhone, au cas où l'application se ferme avant « Terminer ».
    private func garderPile() {
        guard let reserve else { return }
        let pile = prise.id
        var gardee = PileGardee(societe: societe?.id, but: prise.but, cadence: prise.cadence)
        for photo in prise.pile {
            for (i, c) in photo.cliches.enumerated() {
                let nom = "\(photo.id)-\(i)"
                guard (try? reserve.poser(c.fichier, nom, dans: pile)) != nil else { continue }
                gardee.photos.append(PileGardee.Photo(nom: nom, lecture: c.lecture, lignes: c.lignes))
            }
        }
        if gardee.photos.isEmpty { reserve.lever(pile) } else { try? reserve.noter(gardee, dans: pile) }
    }

    /// Des photos prises, et jamais envoyées. Vrai s'il y en avait : elles sont sous la lampe.
    @discardableResult func reprendrePile() -> Bool {
        guard !fige, !trie, lampe != .prise else { return false }
        // Refermée sans l'envoyer : elle est encore là, même si la dernière photo se lit toujours.
        if prise.etape == .enMain, !prise.pile.isEmpty {
            eclairer(.prise)
            return true
        }
        guard let reserve, let (id, gardee) = reserve.piles(PileGardee.self).first(where: { $0.contenu.societe == societe?.id }) else { return false }
        let connus = mois?.fournisseurs.map(\.nom) ?? []
        var reprise = Prise(id: id, but: gardee.but, cadence: gardee.cadence)
        reprise.pile = gardee.photos.compactMap { p in
            guard let fichier = reserve.photo(p.nom, dans: id) else { return nil }
            let c = Cliche(fichier: fichier, lecture: p.lignes.isEmpty ? p.lecture : Lecture(lignes: p.lignes, connus: connus), lignes: p.lignes)
            return Prise.Photo(apercu: c, cliches: [c])
        }
        guard !reprise.pile.isEmpty else { return false }
        reprise.etape = .enMain
        prise = reprise
        enMain = nil
        neufs = 0
        eclairer(.prise)
        return true
    }
}

/// Ce que l'iPhone garde de la pile.
private nonisolated struct PileGardee: Codable {
    struct Photo: Codable {
        var nom: String
        var lecture: Lecture
        var lignes: [String]
    }

    var societe: Societe.ID?
    var but: Prise.But
    var cadence: Cadence
    var photos: [Photo] = []
}
