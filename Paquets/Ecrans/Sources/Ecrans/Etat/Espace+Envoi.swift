import Foundation
import Noyau
import SwiftUI

/// Tout ce que le client donne est gardé sur l'iPhone, puis envoyé. Sans réseau, ça attend, et ça repart tout seul.
extension Espace {
    /// Est-ce de la société affichée qu'on parle ?
    func ici(_ s: Societe.ID?) -> Bool { s == nil || s == societe?.id }

    /// Ce qui s'affiche : la liste du cabinet, avec ce qu'il ne sait pas encore.
    func recalculer() {
        var m = base
        for r in carnet where ici(r.societe) { m.appliquer(r) }
        for e in file.envois where e.enCours {
            if let d = attente[e.id], ici(d.societe) { m.attendre(e.id, d) }
        }
        for g in rouverts { m.bilan?.noter(nil, pour: g) }
        // Qui ne fait qu'envoyer des factures ne voit pas l'année de la société.
        if !voitTout { m.bilan = nil }
        if mois != m.mois { mois = m.mois }
        if bilan != m.bilan { bilan = m.bilan }
        if enPreparation != (m.enPreparation == true) { enPreparation.toggle() }
        // Tout est arrivé chez ce fournisseur, et pas par lui : sa page n'a plus rien à montrer.
        if case .fournisseur(let clef)? = chemins[.achats]?.last, chez(clef) == nil { _ = chemins[.achats]?.popLast() }
        var g = baseGestion
        for r in carnet where ici(r.societe) { g?.appliquer(r) }
        if gestion != g { gestion = g }
        poserRappel()
    }

    /// Combien attendent ici. Celui qui part, ou qui va partir tout de suite, ne compte pas.
    var attendent: Int { file.envois.count { $0.etat == .attend && (!reseau || $0.essais > 0) } }

    // MARK: Les papiers

    /// Un papier à envoyer, et le paiement qu'il explique.
    struct Piece {
        var cliche: Cliche
        var paiement: Paiement.ID?
        var genre: Depot.Genre

        init(_ cliche: Cliche, paiement: Paiement.ID? = nil, genre: Depot.Genre = .papier) {
            self.cliche = cliche
            self.paiement = paiement
            self.genre = genre
        }
    }

    /// Ce que sont devenus des papiers envoyés ensemble.
    struct Parti {
        var recus: [(id: Envoi.ID, recu: Recu)] = []
        var attendent = 0
        var deja = 0
        var refus: [Envoi.Refus] = []
    }

    /// Ce qui vient d'être gardé sur l'iPhone, prêt à partir.
    struct Garde {
        var envois: [Envoi.ID] = []
        var deja = 0
        var refus: [Envoi.Refus] = []
    }

    /// Ils sont tous gardés avant que le premier parte : l'application peut se fermer au milieu.
    /// `secondes` : le temps qu'il a pour changer d'avis.
    func garder(_ pieces: [Piece], geste: Geste.ID? = nil, chez: Societe.ID? = nil, dans secondes: Double = 0) -> Garde {
        var garde = Garde()
        for p in pieces {
            let c = p.cliche
            let depot = Depot(fichier: c.fichier, genre: p.genre, lecture: c.lecture, origine: c.origine, societe: chez ?? societe?.id, paiement: p.paiement, geste: geste)
            var envoi = Envoi(empreinte: depot.empreinte, nom: c.lecture.fournisseur ?? "", octets: max(1, c.fichier.count), pages: c.pages)
            if secondes > 0 { envoi.reprise = .now.addingTimeInterval(secondes) }
            switch file.ajouter(envoi) {
            case .accepte:
                attente[envoi.id] = depot
                try? reserve?.garder(envoi, depot)
                garde.envois.append(envoi.id)
            case .dejaEnvoye: garde.deja += 1
            case .refuse(let raison): garde.refus.append(raison)
            }
        }
        withAnimation(mouvement(.glisse)) { recalculer() }
        return garde
    }

    /// Les fait partir maintenant, l'un après l'autre.
    func porter(_ ids: [Envoi.ID]) async -> Parti {
        var parti = Parti()
        for id in ids {
            do throws(Envoi.Refus) {
                if let recu = try await partir(id) { parti.recus.append((id: id, recu: recu)) } else { parti.attendent += 1 }
            } catch {
                parti.refus.append(error)
            }
        }
        programmer()
        return parti
    }

    func envoyer(_ pieces: [Piece], geste: Geste.ID? = nil, chez: Societe.ID? = nil) async -> Parti {
        let garde = garder(pieces, geste: geste, chez: chez)
        var parti = await porter(garde.envois)
        parti.deja = garde.deja
        parti.refus = garde.refus + parti.refus
        return parti
    }

    /// Vide : il attend ici, il repartira tout seul.
    private func partir(_ id: Envoi.ID) async throws(Envoi.Refus) -> Recu? {
        guard let depot = attente[id] else {
            // Sans son original, il bloquerait la file.
            if file[id]?.enCours == true { file.oublier(id) }
            return nil
        }
        guard reseau else { return nil }
        if case .part? = file[id]?.etat { return nil }
        file.avance(id, 0)
        let recu: Recu
        do {
            recu = try await source.deposer(id, depot)
        } catch {
            // Son accès a pu se fermer pendant ce temps.
            guard attente[id] != nil else { return nil }
            guard let refus = error as? Envoi.Refus else {
                file.echoue(id, a: .now)
                return nil
            }
            file.refuse(id, refus)
            lacher(id)
            // Il peut le reprendre en photo, même pareil.
            parties = []
            withAnimation(mouvement(.glisse)) { recalculer() }
            throw refus
        }
        guard attente[id] != nil else { return nil }
        file.recu(id)
        lacher(id)
        arriver(id, recu, depot)
        return recu
    }

    func lacher(_ id: Envoi.ID) {
        attente[id] = nil
        reserve?.oublier(id)
    }

    /// Le cabinet l'a : sa ligne avance, et son trajet commence.
    private func arriver(_ id: Envoi.ID, _ recu: Recu, _ depot: Depot) {
        guard ici(depot.societe) else { return }
        withAnimation(mouvement(.glisse)) {
            base.recevoir(recu, depot)
            switch recu {
            case .papier(let p):
                if !papiers.contains(where: { $0.id == p.id }) { papiers.insert(p, at: 0) }
                suivre(p.id)
            case .courrier(let c):
                if !messages.contains(where: { $0.id == id }) { messages.append(Message(id: id, auteur: .client, texte: "", courrier: c)) }
            case .fichier: break
            }
            recalculer()
        }
        if depot.geste != nil { recompter() }
        if depot.genre == .aTrier, lampe == nil { dire(Paroles.jeTrie) }
    }

    /// Plusieurs factures pour un même geste : c'est le cabinet qui les compte.
    private func recompter() {
        guard !fige else { return }
        let demandee = societe?.id
        Task {
            guard let m = try? await source.manque(), societe?.id == demandee, ici(m.societe) else { return }
            base = m
            recalculer()
        }
    }

    private func suivre(_ id: Papier.ID) {
        taches[.suivi(id)]?.cancel()
        taches[.suivi(id)] = Task {
            for await p in await source.suivre(id) {
                guard !Task.isCancelled, papiers.contains(where: { $0.id == id }) else { return }
                changer(p)
            }
            if !Task.isCancelled { taches[.suivi(id)] = nil }
        }
    }

    /// Il avance chez le cabinet. Celui que personne n'avait encore reconnu : le robot dit ce que c'était.
    private func changer(_ p: Papier) {
        guard let i = papiers.firstIndex(where: { $0.id == p.id }), papiers[i] != p else { return }
        let trie = papiers[i].nature == .document && papiers[i].etat == nil
        withAnimation(mouvement(.route)) { papiers[i] = p }
        if trie, lampe == nil { dire(Paroles.trie(p, collaborateur), pendant: 4.2) }
    }

    /// Tous ses papiers, tels que le cabinet les voit maintenant. Celui qui vient de partir n'y est pas encore : il garde sa place.
    /// Deux tickets sur la même photo : le cabinet en fait deux papiers, et la photo s'en va.
    func recevoir(_ liste: [Papier]) {
        for p in liste { changer(p) }
        let connus = Set(liste.map(\.id) + liste.compactMap(\.parent)), partent = papiers.filter { !connus.contains($0.id) }
        withAnimation(mouvement(.route)) { papiers = partent + liste }
    }

    // MARK: Ce qui attend

    /// Tout ce qui attendait part, dans l'ordre : les papiers, puis ses réponses, que le cabinet ne prend qu'une fois son visage reconnu.
    func rattraper() async {
        await expedier()
        await repondreEnAttente()
        programmer()
    }

    private func expedier() async {
        guard !rattrape, !fige, connu else { return }
        rattrape = true
        defer { rattrape = false }
        var refus: Envoi.Refus?
        while let envoi = file.prochain(a: .now, reseau: reseau) {
            do throws(Envoi.Refus) {
                _ = try await partir(envoi.id)
            } catch {
                refus = error
            }
        }
        // Sa ligne est revenue dans la liste : on dit pourquoi.
        if let refus { dire(Paroles.refuse(refus), pendant: 4.2) }
    }

    /// Il quitte l'application pendant qu'un papier part : l'iPhone lui laisse le temps d'arriver.
    func finirDePartir() async {
        await expedier()
        while file.part, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(300)) }
    }

    /// L'iPhone réveille l'application sans l'ouvrir : ce qui attend part, sans rien montrer et sans visage. Vrai s'il ne reste rien.
    public func envoyerSansOuvrir() async -> Bool {
        guard connu else { return true }
        relireReserve()
        file.reprendre()
        await finirDePartir()
        return file.enAttente == 0
    }

    /// Le cabinet n'a pas répondu : on y revient, de plus en plus rarement.
    func programmer() {
        guard !fige, reseau, connu else { return }
        let reponses: Date? = carnet.isEmpty ? nil : Date.now.addingTimeInterval(30)
        guard let quand = [file.prochaineReprise, reponses].compactMap({ $0 }).min() else { return }
        taches[.reprise]?.cancel()
        taches[.reprise] = Task {
            try? await Task.sleep(for: .seconds(max(1, quand.timeIntervalSinceNow)))
            // Dans une tâche à elle : celle-ci sera remplacée pendant ce temps.
            if !Task.isCancelled { Task { await rattraper() } }
        }
    }

    /// Ce que l'application gardait quand elle s'est fermée, et ce que « Partager » y a laissé.
    func relireReserve() {
        guard let reserve else { return }
        for g in reserve.papiers(sauf: Set(attente.keys)) {
            if case .accepte = file.ajouter(g.envoi) { attente[g.envoi.id] = g.depot } else { reserve.oublier(g.envoi.id) }
        }
        if carnet.isEmpty { carnet = reserve.reponses() }
        recalculer()
    }

    // MARK: Ses réponses

    /// Notée tout de suite à l'écran, gardée, puis envoyée.
    func repondre(_ quoi: Reponse.Quoi) {
        carnet.append(Reponse(societe: societe?.id, quoi: quoi, le: horloge()))
        try? reserve?.garder(carnet)
        recalculer()
        guard !fige else { return }
        Task { await repondreEnAttente() }
    }

    func repondreEnAttente() async {
        guard !repond, reseau, !fige, connu else { return }
        repond = true
        defer { repond = false }
        while let r = carnet.first {
            var pris = true
            do {
                try await source.repondre(r)
            } catch {
                guard error is PasPris else { return programmer() }
                pris = false
            }
            // Son accès a pu se fermer pendant ce temps.
            guard carnet.first == r else { return }
            carnet.removeFirst()
            try? reserve?.garder(carnet)
            if !pris {
                withAnimation(mouvement(.glisse)) {
                    if case .message(let id, _) = r.quoi { messages.removeAll { $0.id == id } }
                    recalculer()
                }
                dire(Paroles.pasPris(collaborateur), pendant: 4.2)
            } else if ici(r.societe) {
                base.appliquer(r)
                baseGestion?.appliquer(r)
            }
        }
    }

    // MARK: Le rappel

    /// Le jour qu'il vient de choisir l'emporte, même si le cabinet ne le sait pas encore.
    var rappelDit: Rappel? {
        carnet.compactMap { r -> Rappel? in
            if case .rappel(let quand) = r.quoi { quand } else { nil }
        }.last
    }

    /// Le rappel suit ce qui manque. `choisi` : il vient de le demander, l'iPhone peut lui poser la question.
    func poserRappel(choisi: Bool = false) {
        guard !fige, porte == .ouverte, etat == .pret else { return }
        let p = Programme(rappel: rappel, manquent: pastille, demande: mois?.demande, tva: gestion?.argent?.prochaineTva?.jour, societe: societe?.id,
                          cabinet: accueil?.previent == true)
        guard choisi || p != rappelPose else { return }
        rappelPose = p
        rappeler(p, choisi: choisi)
    }

    /// Son accès est fermé : plus aucun message.
    func retirerRappel() {
        rappelPose = nil
        rappeler(Programme(rappel: .jamais, manquent: 0), choisi: false)
    }

    /// L'un après l'autre : c'est le dernier qui reste.
    private func rappeler(_ p: Programme, choisi: Bool) {
        let avant = taches[.rappel]
        taches[.rappel] = Task {
            await avant?.value
            await services.rappeler(p, choisi)
            if choisi { await lirePermis() }
        }
    }
}

extension Depot {
    /// Le même papier, pour la même société, a toujours la même empreinte : il ne compte qu'une fois.
    var empreinte: String {
        let ecrit: [String?] = [lecture.fournisseur, lecture.numero, lecture.montant?.complet, lecture.jour?.complet, paiement, geste]
        // Les papiers dessinés de la démonstration n'ont pas d'original.
        let original = fichier.isEmpty ? Data(ecrit.map { $0 ?? "" }.joined(separator: "|").utf8) : fichier
        return Empreinte.de(Data((societe ?? "").utf8), original)
    }
}
