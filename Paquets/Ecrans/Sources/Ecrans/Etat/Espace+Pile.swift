import Foundation
import Noyau
import SwiftUI

/// Des photos avant d'envoyer : une facture ou dix, d'une page ou de plusieurs.
extension Espace {
    // MARK: La prochaine photo

    /// Un ticket Z n'a pas de deuxième page.
    private var peutSuivre: Bool { natureVisee != .ticketZ }

    /// Un relevé est seul dans son mois, un document demandé est seul sur sa ligne, un courrier part seul.
    private var peutChanger: Bool {
        if case .papier = prise.but { return natureVisee != .releve && natureVisee != .document }
        return aPrendreEncore > 1
    }

    /// « Page 2 » ou « Autre facture », quand les deux sont possibles.
    var aChoisir: Bool { !prise.pile.isEmpty && prise.ouverte && peutSuivre && peutChanger }

    /// La prochaine photo est la page suivante du même papier. Le robot le devine, et le client a le dernier mot.
    var laSuite: Bool {
        guard !prise.pile.isEmpty, peutSuivre else { return false }
        return !peutChanger || (prise.suite ?? reste.attend)
    }

    var enLecture: Bool { prise.pile.last?.cliches.isEmpty == true }

    /// Le numéro de la page qui suit : celui que le papier annonce, sinon une de plus.
    var pageSuivante: Int {
        if !enLecture, case .page(let n, _) = reste { return n }
        return (prise.tas.last?.count ?? 0) + 1
    }

    /// Il touche « Page 2 » ou « Autre facture ». Rien n'est pris : il a le temps de tourner la feuille.
    func annoncer(suite: Bool) {
        guard aChoisir, prise.etape != .prend else { return }
        withAnimation(mouvement(.bref)) {
            prise.suite = suite
            viser()
        }
    }

    /// La prochaine photo, vue de l'appareil.
    func devant(_ quoi: Sujet.Quoi, connus: [String]) -> Sujet {
        let suite = laSuite, papiers = prise.papiers
        return Sujet(
            quoi: quoi, connus: connus, papier: suite ? papiers - 1 : papiers, page: suite ? pageSuivante : 1,
            coteACote: !suite && papiers > 0 && peutChanger, enLecture: enLecture, essai: essaiPhoto
        )
    }

    // MARK: Prendre

    /// La photo va sur la pile, et l'appareil est déjà prêt pour la suivante. Il ne s'arrête jamais pour lire.
    func empiler() async {
        let id = prise.id, pris = sujet, reprise = prise.refaire > 0
        let suite = laSuite, choisie = prise.suite != nil || !peutSuivre || !peutChanger
        prise.sujet = pris
        withAnimation(mouvement(.bref)) { prise.etape = .prend }
        let instantane = await appareil.enchainer(pris)
        guard estLa(id) else { return }
        guard let instantane else {
            ratees += 1
            dire(Paroles.refuse(.illisible))
            return viser()
        }
        let photo = Prise.Photo(apercu: instantane.apercu, suite: suite, choisie: choisie, reprise: reprise)
        withAnimation(mouvement(.glisse)) {
            prise.pile.append(photo)
            prise.suite = nil
            declics += 1
            // Il a pu toucher la croix pendant le déclic : la photo compte quand même.
            if prise.etape == .prend { viser() }
        }
        lectures[photo.id] = Task {
            let lus = await instantane.lecture.value
            noter(lus, sur: photo.id)
            lectures[photo.id] = nil
            if estLa(id) { await direSiTicketCarte() }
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
            if nets.count == 1, dejaLa(nets[0], sauf: photo) {
                retirer(i)
                dire(Paroles.dejaRecue)
            } else if let premier = nets.first {
                prise.pile[i].cliches = nets
                prise.pile[i].apercu = premier
                // Il est allé plus vite que la lecture : ce qui est écrit dessus range la page à sa place.
                if !prise.pile[i].choisie, i > 0, let avant = prise.pile[i - 1].cliches.last?.lecture {
                    prise.pile[i].suite = premier.lecture.suit(avant) || (prise.pile[i].suite && !premier.lecture.autreNumero(que: avant))
                }
            } else {
                retirer(i)
                ratees += 1
            }
        }
        garderPile()
    }

    /// La même page, une seconde fois : il a appuyé deux fois, ou remis le même papier.
    private func dejaLa(_ c: Cliche, sauf photo: UUID) -> Bool {
        prise.pile.contains { p in p.id != photo && p.cliches.contains { Lecture.memePage($0.lecture, $0.lignes, c.lecture, c.lignes) } }
    }

    /// Elle s'en va, et la prochaine reprend sa place. Si c'était la première page, les suivantes restent ensemble.
    private func retirer(_ i: Int) {
        let suite = prise.pile[i].suite, entame = i + 1 < prise.pile.count && prise.pile[i + 1].suite
        if !suite, entame { prise.pile[i + 1].suite = false }
        prise.pile.remove(at: i)
        prise.suite = prise.pile.isEmpty ? nil : suite || entame
    }

    /// Ce qu'il manque encore au dernier papier, d'après les pages déjà prises.
    var reste: Reste {
        guard let tas = prise.tas.last else { return .rien }
        let pages = Array(tas[0].cliches.suffix(1)) + tas.dropFirst().flatMap(\.cliches)
        let document = natureVisee == .document
        guard let derniere = pages.last?.lecture, document || derniere.nature != .ticketCarte else { return .rien }
        let reste = Reste(apres: pages.map(\.lecture.folio))
        // Un Kbis n'a pas de total. S'il annonce ses pages, on les attend quand même.
        if document, reste == .total { return .rien }
        // Il manque seulement le mot « Total » : si son paiement se trouve quand même, on ne demande rien.
        if reste == .total, case .sur = Rapprochement.chercher(derniere, dans: mois?.fournisseurs ?? []) { return .rien }
        return reste
    }

    /// Le ticket du terminal de carte, tout seul : on le dit tout de suite, pas après « Envoyer ».
    /// Une attestation « à conserver » lui ressemble : celle qu'on attend n'en est jamais un.
    private func direSiTicketCarte() async {
        guard natureVisee != .document, prise.pile.count == 1, prise.pile[0].cliches.first?.lecture.nature == .ticketCarte, prise.etape == .vise || prise.etape == .net else { return }
        await terminer()
    }

    // MARK: Terminer

    /// « Envoyer » : tout part d'un coup.
    func terminer() async {
        guard !prise.pile.isEmpty, !trie else { return }
        trie = true
        defer { trie = false }
        taches[.viseur]?.cancel()
        appareil.fermer()
        let id = prise.id, but = prise.but, chez = societe?.id
        var photos = prise.pile
        prise.sujet = sujet
        passer(.lit)
        // Les dernières se lisent encore.
        for i in photos.indices {
            if let lecture = lectures[photos[i].id] { photos[i].cliches = await lecture.value }
        }
        // En se lisant, elles ont pu se regrouper.
        if prise.id == id { photos = prise.pile }
        let pages = Self.separer(photos)
        guard !pages.isEmpty else {
            if estLa(id) { viser() }
            return
        }
        let papiers = await reunir(pages)
        if estLa(id) { return await recevoir(papiers) }
        // Il a refermé avant la fin : tout part quand même, sans rien lui demander. Une autre société est ouverte : ses photos l'attendent chez la sienne.
        guard societe?.id == chez else { return }
        switch but {
        case .geste(let g): _ = await envoyer(papiers.map { Piece($0) }, geste: g)
        case .courrier: _ = await envoyer(papiers.map { Piece($0, genre: .courrier) })
        case .papier, .stock: _ = await envoyer(places(papiers, but))
        }
        reserve?.lever(id)
    }

    /// Les pages de chaque papier, comme il les a prises.
    private static func separer(_ photos: [Prise.Photo]) -> [[Cliche]] {
        var papiers: [[Cliche]] = []
        for photo in photos {
            for (i, c) in photo.cliches.enumerated() {
                if i == 0, photo.suite, !papiers.isEmpty { papiers[papiers.count - 1].append(c) } else { papiers.append([c]) }
            }
        }
        return papiers
    }

    /// Des photos choisies dans l'iPhone : ce sont elles qui disent lesquelles vont ensemble.
    static func regrouper(_ cliches: [Cliche]) -> [[Cliche]] {
        var papiers: [[Cliche]] = []
        for c in cliches {
            if let avant = papiers.last?.last, c.lecture.suit(avant.lecture) { papiers[papiers.count - 1].append(c) } else { papiers.append([c]) }
        }
        return papiers
    }

    /// Un seul fichier par papier, avec toutes ses pages.
    func reunir(_ papiers: [[Cliche]]) async -> [Cliche] {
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
        let combien = prise.etape == .enMain ? prise.papiers : 0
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

    /// La dernière seulement : il s'est trompé de page, ou de papier.
    func effacerDerniere() {
        guard prise.pile.count > 1 else { return effacerPile() }
        withAnimation(mouvement(.glisse)) {
            prise.pile.removeLast()
            prise.suite = nil
        }
        garderPile()
    }

    func effacerPile() {
        reserve?.lever(prise.id)
        eteindre()
        prise.pile = []
        dire(Paroles.efface)
    }

    /// Sur l'iPhone, au cas où l'application se ferme avant « Envoyer ».
    private func garderPile() {
        guard let reserve else { return }
        let pile = prise.id
        var gardee = PileGardee(societe: societe?.id, but: prise.but, parJour: prise.parJour)
        for photo in prise.pile {
            for (i, c) in photo.cliches.enumerated() {
                let nom = "\(photo.id)-\(i)"
                guard (try? reserve.poser(c.fichier, nom, dans: pile)) != nil else { continue }
                gardee.photos.append(PileGardee.Photo(nom: nom, lecture: c.lecture, lignes: c.lignes, suite: i == 0 && photo.suite))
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
        let connus = nomsConnus
        var reprise = Prise(id: id, but: gardee.but, parJour: gardee.parJour)
        reprise.pile = gardee.photos.compactMap { p in
            guard let fichier = reserve.photo(p.nom, dans: id) else { return nil }
            let c = Cliche(fichier: fichier, lecture: p.lignes.isEmpty ? p.lecture : Lecture(lignes: p.lignes, connus: connus), lignes: p.lignes)
            return Prise.Photo(apercu: c, cliches: [c], suite: p.suite, choisie: true)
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
        var suite: Bool
    }

    var societe: Societe.ID?
    var but: Prise.But
    var parJour: Bool
    var photos: [Photo] = []
}
