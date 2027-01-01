import Foundation
import Noyau
import SwiftUI

/// Les photos qu'il prend : une facture ou dix, d'une page ou de plusieurs. Chaque papier complet part tout seul.
extension Espace {
    // MARK: La prochaine photo

    /// Un ticket Z n'a pas de deuxième page.
    private var peutSuivre: Bool { natureVisee != .ticketZ }

    /// Un relevé est seul dans son mois, un document demandé est seul sur sa ligne, un courrier part seul.
    private var peutChanger: Bool {
        if case .papier = prise.but { return natureVisee != .releve && natureVisee != .document }
        return gesteVise.map { !$0.suffitDUn && $0.aTrouver > 1 } ?? false
    }

    /// Il a touché une ligne : c'est ce papier-là qu'on attend, pas plusieurs côte à côte.
    private var unSeul: Bool { if case .papier(_?) = prise.but { true } else { false } }

    /// La prochaine photo est la page suivante du même papier. Le robot le devine, et le client a le dernier mot.
    var laSuite: Bool {
        guard !prise.pile.isEmpty, peutSuivre, !prise.close else { return false }
        return !peutChanger || (prise.suite ?? reste.attend)
    }

    var enLecture: Bool { prise.pile.last?.cliches.isEmpty == true }

    /// Le numéro de la page qui suit : celui que le papier annonce, sinon une de plus.
    var pageSuivante: Int {
        if !enLecture, case .page(let n, _) = reste { return n }
        return (prise.tas.last?.count ?? 0) + 1
    }

    /// Un relevé, un contrat : rien ne dit combien de pages il a. Une attestation, un RIB tiennent sur une feuille.
    private var sansFin: Bool {
        let lue = prise.pile.last?.cliches.last?.lecture
        if lue?.sorte?.tientSurUnePage == true { return false }
        return [natureVisee, lue?.nature ?? natureVisee].contains { $0 == .releve || $0 == .document }
    }

    /// Le dernier papier attend une autre page, ou qu'il dise « C'est tout ».
    var attendSuite: Bool {
        guard !prise.pile.isEmpty, !enLecture, !prise.close, peutSuivre else { return false }
        return prise.suite == true || reste.attend || (sansFin && reste != .complet)
    }

    /// Un papier de plusieurs pages est commencé : sa carte reste là, même pendant qu'une page se lit.
    var pagesEnMain: Bool { attendSuite || (enLecture && !prise.close && (prise.tas.last?.count ?? 0) > 1) }

    /// La prochaine photo, vue de l'appareil.
    func devant(_ quoi: Sujet.Quoi, connus: [String]) -> Sujet {
        let suite = laSuite, papiers = prise.papiers
        return Sujet(
            quoi: quoi, connus: connus, papier: suite ? papiers - 1 : papiers, page: suite ? pageSuivante : 1,
            coteACote: !suite && peutChanger && !unSeul, enLecture: enLecture, essai: essaiPhoto
        )
    }

    // MARK: Prendre

    /// La photo est prise, et l'appareil est déjà prêt pour la suivante. Il ne s'arrête jamais pour lire.
    func empiler(seule: Bool = false) async {
        let id = prise.id, pris = sujet, reprise = prise.refaire > 0
        let suite = laSuite, choisie = prise.suite != nil || !peutSuivre || !peutChanger
        prise.sujet = pris
        withAnimation(mouvement(.bref)) { prise.etape = .prend }
        capte = true
        let instantane = await appareil.enchainer(pris)
        capte = false
        guard estLa(id) else { return veiller() }
        guard let instantane else {
            ratees += 1
            dire(Paroles.refuse(.illisible))
            return apresDeclic()
        }
        let photo = Prise.Photo(apercu: instantane.apercu, suite: suite, choisie: choisie, reprise: reprise, seule: seule)
        withAnimation(mouvement(.glisse)) {
            prise.pile.append(photo)
            prise.suite = nil
            prise.close = false
            prise.dejaPris = true
        }
        declics += 1
        // Elle n'est pas encore lue, mais elle est déjà gardée.
        garderPile()
        apresDeclic()
        suivreLecture(photo.id, instantane.lecture)
    }

    /// Ce qui se lit pendant qu'il prend la suivante.
    private func suivreLecture(_ photo: UUID, _ lecture: Task<[Cliche], Never>) {
        let id = prise.id
        lectures[photo] = Task {
            let lus = await lecture.value
            noter(lus, sur: photo)
            lectures[photo] = nil
            if estLa(id) { Task { await avancer() } }
            return lus.filter { $0.refus == nil }
        }
    }

    /// Prêt pour la suivante. Une question a pu se poser pendant le déclic : l'appareil l'attend.
    private func apresDeclic() {
        if prise.etape == .prend { withAnimation(mouvement(.glisse)) { viser() } } else { veiller() }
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
            } else if nets.count == 1, passant(prise.pile[i], nets[0].lecture) {
                retirer(i)
                dire(Paroles.pasUnPapier, pendant: 4.2)
            } else if let premier = nets.first {
                prise.pile[i].cliches = nets
                prise.pile[i].apercu = premier
                // Il est allé plus vite que la lecture : ce qui est écrit dessus range la page à sa place.
                if !prise.pile[i].choisie {
                    if i > 0, let avant = prise.pile[i - 1].cliches.last?.lecture {
                        prise.pile[i].suite = premier.lecture.suit(avant) || (prise.pile[i].suite && !premier.lecture.autreNumero(que: avant))
                    } else if i == 0 {
                        rejoindre(premier.lecture)
                    }
                }
            } else {
                retirer(i)
                ratees += 1
            }
        }
        garderPile()
        juger()
    }

    /// La page suivante de celui qui vient de partir : les deux n'en font qu'un, et repartent ensemble.
    private func rejoindre(_ lue: Lecture) {
        guard let p = partance, let avant = p.photos.last?.cliches.last?.lecture, lue.suit(avant), retenir(p) else { return }
        rendre(p, suite: true)
    }

    /// Un livre, une lettre posée sur la table : l'appareil l'a pris tout seul, et rien ne dit que c'est un achat. S'il appuie, il part.
    private func passant(_ photo: Prise.Photo, _ lue: Lecture) -> Bool {
        photo.seule && !photo.suite && deComptes && !lue.reconnue
    }

    /// Ce qu'on attend de lui porte un montant, ou dit ce que c'est. Un document demandé, un courrier, non.
    var deComptes: Bool {
        guard case .papier = prise.but else { return false }
        return documentVise(prise.but) == nil
    }

    /// La même page, une seconde fois : il a appuyé deux fois, ou le papier est resté sur la table.
    private func dejaLa(_ c: Cliche, sauf photo: UUID) -> Bool {
        let siennes = (prise.tenues + prise.pile).filter { $0.id != photo }.flatMap(\.cliches)
        return siennes.contains { Lecture.memePage($0.lecture, $0.lignes, c.lecture, c.lignes) }
            || parties.contains { Lecture.memePage($0.lecture, $0.lignes, c.lecture, c.lignes) }
    }

    /// Les pages d'un papier qui s'en va. Il change d'avis, ou le cabinet n'arrive pas à les lire : il pourra les reprendre.
    func retenirPages(_ photos: [Prise.Photo]) {
        let pages = photos.flatMap(\.cliches).map { PageLue(lecture: $0.lecture, lignes: $0.lignes) }
        parties = Array((parties + pages).suffix(20))
    }

    func oublierPages(_ photos: [Prise.Photo]) {
        for c in photos.flatMap(\.cliches) { parties.removeAll { $0.lecture == c.lecture && $0.lignes == c.lignes } }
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
        if reste == .total, case .sur = Rapprochement.chercher(derniere, dans: dus) { return .rien }
        return reste
    }

    // MARK: Un papier complet part

    /// Le premier papier de la pile, une fois toutes ses pages lues : combien de photos. Vide : il en attend une autre.
    private var complet: Int? {
        let tas = prise.tas
        guard let premier = tas.first, premier.allSatisfy({ !$0.cliches.isEmpty }) else { return nil }
        // Une autre photo suit. Tant qu'elle n'est pas lue, elle en est peut-être la page suivante.
        if tas.count > 1 { return tas[1][0].cliches.isEmpty && !tas[1][0].choisie ? nil : premier.count }
        return attendSuite ? nil : premier.count
    }

    /// Chaque papier part dès qu'il est complet, l'un après l'autre. Une question arrête tout jusqu'à sa réponse.
    func avancer() async {
        guard !trie else { return }
        trie = true
        defer { trie = false }
        let id = prise.id
        while estLa(id), !prise.etape.demande, prise.tenues.isEmpty, let n = complet {
            let photos = Array(prise.pile.prefix(n))
            withAnimation(mouvement(.glisse)) {
                prise.pile.removeFirst(n)
                prise.tenues = photos
                if prise.pile.isEmpty {
                    prise.suite = nil
                    prise.close = false
                }
            }
            juger()
            let papiers = await reunir(Self.separer(photos))
            guard estLa(id) else { return }
            await recevoir(papiers)
        }
    }

    /// « C'est tout » : le dernier papier part avec les pages qu'il a.
    func terminer() {
        withAnimation(mouvement(.bref)) {
            prise.close = true
            prise.suite = nil
        }
        juger()
        Task { await avancer() }
    }

    /// Les pages de chaque papier, comme il les a prises.
    static func separer(_ photos: [Prise.Photo]) -> [[Cliche]] {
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

    /// Il commence autre chose : ce qui attendait une page ou une réponse part tel quel, sans rien lui demander.
    func laisser() {
        let restees = prise.tenues + prise.pile, but = prise.but, clef = clefVisee, id = prise.id, chez = societe?.id
        guard !restees.isEmpty, !fige else { return }
        // Les dernières se lisent encore.
        let enCours = restees.map { lectures[$0.id] }
        Task {
            var photos = restees
            for i in photos.indices where photos[i].cliches.isEmpty {
                if let lecture = enCours[i] { photos[i].cliches = await lecture.value }
            }
            await confier(reunir(Self.separer(photos)), but, de: clef, chez: chez)
            reserve?.lever(id)
        }
    }

    /// Ces papiers partent tels quels, chez la société où il les a pris : le cabinet leur trouvera leur place. `clef` : le fournisseur dont il les montrait.
    func confier(_ papiers: [Cliche], _ but: Prise.But, de clef: String? = nil, chez: Societe.ID?) async {
        let lisibles = papiers.filter { $0.refus == nil }
        guard !lisibles.isEmpty else { return }
        switch but {
        case .geste(let g): _ = await envoyer(lisibles.map { Piece($0) }, geste: g, chez: chez)
        case .courrier: _ = await envoyer(lisibles.map { Piece($0, genre: .courrier) }, chez: chez)
        case .papier, .stock: _ = await envoyer(ici(chez) ? places(lisibles, but, chez: clef) : lisibles.map { Piece($0) }, chez: chez)
        }
    }

    /// Les pages qui attendaient leur suite : il n'en veut plus.
    func effacerPile() {
        withAnimation(mouvement(.glisse)) {
            prise.pile = []
            prise.suite = nil
            prise.close = false
            prise.refaire = 0
        }
        garderPile()
        suivante()
        dire(Paroles.efface)
    }

    /// Sur l'iPhone, au cas où l'application se ferme avant qu'elles partent.
    func garderPile() {
        guard let reserve else { return }
        let pile = prise.id
        var gardee = PileGardee(societe: societe?.id, but: prise.but, parJour: prise.parJour)
        for photo in prise.tenues + prise.pile {
            if photo.cliches.isEmpty, !photo.apercu.fichier.isEmpty {
                let nom = "\(photo.id)"
                guard (try? reserve.poser(photo.apercu.fichier, nom, dans: pile)) != nil else { continue }
                gardee.photos.append(PileGardee.Photo(nom: nom, lecture: photo.apercu.lecture, lignes: [], suite: photo.suite, aLire: true))
            }
            for (i, c) in photo.cliches.enumerated() {
                let nom = "\(photo.id)-\(i)"
                guard (try? reserve.poser(c.fichier, nom, dans: pile)) != nil else { continue }
                gardee.photos.append(PileGardee.Photo(nom: nom, lecture: c.lecture, lignes: c.lignes, suite: i == 0 && photo.suite))
            }
        }
        if gardee.photos.isEmpty { reserve.lever(pile) } else { try? reserve.noter(gardee, dans: pile) }
    }

    /// Des photos prises, et jamais parties : l'application s'est fermée avant. Elles reprennent leur chemin.
    func reprendrePile() {
        guard !fige, !trie, !prise.retient, prise.ouverte, let reserve else { return }
        guard let (id, gardee) = reserve.piles(PileGardee.self).first(where: { $0.contenu.societe == societe?.id }) else { return }
        let connus = nomsConnus
        var reprise = Prise(id: id, but: gardee.but, parJour: gardee.parJour)
        reprise.pile = gardee.photos.compactMap { p in
            guard let fichier = reserve.photo(p.nom, dans: id) else { return nil }
            let c = Cliche(fichier: fichier, lecture: p.lignes.isEmpty ? p.lecture : Lecture(lignes: p.lignes, connus: connus), lignes: p.lignes)
            return Prise.Photo(apercu: c, cliches: p.aLire == true ? [] : [c], suite: p.suite, choisie: true)
        }
        guard !reprise.pile.isEmpty else { return reserve.lever(id) }
        poserAppareil()
        prise = reprise
        enMain = nil
        // Celles que l'iPhone n'avait pas fini de lire.
        for photo in reprise.pile where photo.cliches.isEmpty {
            let vu = sujet, fichier = photo.apercu.fichier
            suivreLecture(photo.id, Task { await appareil.lire([fichier], vu, origine: .photo) })
        }
        veiller()
        Task { await avancer() }
    }
}

/// Ce que l'iPhone garde de la pile.
private nonisolated struct PileGardee: Codable {
    struct Photo: Codable {
        var nom: String
        var lecture: Lecture
        var lignes: [String]
        var suite: Bool
        /// L'application s'est fermée avant de l'avoir lue.
        var aLire: Bool?
    }

    var societe: Societe.ID?
    var but: Prise.But
    var parJour: Bool
    var photos: [Photo] = []
}
