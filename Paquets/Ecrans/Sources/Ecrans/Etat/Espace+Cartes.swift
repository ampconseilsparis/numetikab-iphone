import Foundation
import Noyau
import SwiftUI

/// Une carte du jeu : une seule chose à faire.
struct AFaire: Hashable, Identifiable {
    enum Quoi: Hashable {
        /// Ce qui manque chez quelqu'un : un relevé, un ticket Z, une ou plusieurs factures.
        case papiers(Fournisseur)
        case question(Question)
        case lettre(ASigner)
        /// Les heures d'un mois.
        case heures(Int)
        /// Le bilan d'une année.
        case annee(Int)
    }

    var quoi: Quoi

    var id: String {
        switch quoi {
        case .papiers(let f): "papiers-" + f.id
        case .question(let q): "question-" + q.id
        case .lettre(let s): "lettre-" + s.id
        case .heures(let mois): "heures-\(mois)"
        case .annee(let annee): "annee-\(annee)"
        }
    }

    /// Le premier paiement dont il manque le papier.
    var paiement: Paiement? { if case .papiers(let f) = quoi { f.paiements.first } else { nil } }
}

/// L'envers d'une carte : ce qui lui manque, puis pourquoi.
enum Dos: Hashable {
    case lesquelles(Fournisseur.ID)
    case pourquoi(Paiement.ID)
}

/// Ce qu'il reste à faire, une carte à la fois.
extension Espace {
    /// Toutes les cartes, dans l'ordre. Ce qu'il remet à plus tard repasse à la fin.
    var jeu: [AFaire] {
        guard etat == .pret else { return [] }
        var cartes: [AFaire] = []
        for f in mois?.aEnvoyer ?? [] {
            var f = f
            f.paiements.removeAll { $0.etat != nil || promis.contains($0.id) }
            if !f.paiements.isEmpty { cartes.append(AFaire(quoi: .papiers(f))) }
        }
        if let q = mois?.question, q.reponse == nil { cartes.append(AFaire(quoi: .question(q))) }
        if voitTout {
            for s in aSigner { cartes.append(AFaire(quoi: .lettre(s))) }
            if let e = equipe, e.envoyees == nil, !e.salaries.isEmpty { cartes.append(AFaire(quoi: .heures(e.mois))) }
            if let b = bilan, !b.aFaire.isEmpty { cartes.append(AFaire(quoi: .annee(b.annee))) }
        }
        let tard = remis.compactMap { id in cartes.first { $0.id == id } }
        return cartes.filter { !remis.contains($0.id) } + tard
    }

    /// Les paiements dont il montre le papier, tant qu'il manque : la ligne touchée, tout un fournisseur, ou ceux qu'il a promis.
    var vises: [Paiement.ID] {
        if case .papier(let p?) = prise.but { return [p].filter(manque) }
        if let clef = prise.chez { return manquants(chez: clef).map(\.id) }
        return promis.filter(manque)
    }

    /// Ce qui manque chez un fournisseur, le mois demandé d'abord.
    func manquants(chez clef: String) -> [Paiement] { dus.filter { $0.nature.estAchat && $0.clef == clef }.flatMap(\.manquants) }

    func manque(_ p: Paiement.ID) -> Bool { fournisseur(de: p).map { $0.1.etat == nil } ?? false }

    /// La carte posée sur l'appareil photo : le papier qu'il s'apprête à montrer, sinon la première du jeu.
    var carteDevant: AFaire? {
        guard let vise = vises.first, let (f, p) = fournisseur(de: vise) else { return jeu.first }
        var seule = f
        seule.paiements = [p]
        // Tout un fournisseur : c'est la même carte jusqu'à sa dernière facture.
        if let clef = prise.chez {
            seule.id = "chez-" + clef
            seule.paiements = manquants(chez: clef)
        }
        return AFaire(quoi: .papiers(seule))
    }

    /// Peut-il dire qu'il ne l'a pas ? Le relevé est obligatoire, et s'en passer se décide par la personne qui dirige.
    func peutDireNon(_ c: AFaire) -> Bool {
        guard voitTout, case .papiers(let f) = c.quoi else { return false }
        return !Motif.proposes(pour: f.nature).isEmpty
    }

    // MARK: Répondre à une carte

    /// « Je l'ai » : un relevé se choisit dans ses fichiers, tout le reste se montre à l'appareil photo.
    func jeLai(_ c: AFaire) {
        guard case .papiers(let f) = c.quoi, let p = f.paiements.first else { return }
        if f.nature == .releve { return choisir(.fichiers, pour: .papier(p.id)) }
        declics += 1
        withAnimation(mouvement(.glisse)) {
            dos = nil
            remis.removeAll { $0 == c.id }
            promis += f.paiements.map(\.id).filter { !promis.contains($0) }
        }
        // Il a passé toutes les cartes : il ne reste qu'à montrer ce qu'il a promis.
        if jeu.isEmpty { aller(.photo) }
    }

    /// « Je ne l'ai pas » : la carte se retourne et demande laquelle, puis pourquoi.
    func jeNeLaiPas(_ c: AFaire) {
        guard peutDireNon(c), case .papiers(let f) = c.quoi, let p = f.paiements.first else { return plusTard(c) }
        motif = nil
        withAnimation(mouvement(.glisse)) { dos = f.paiements.count > 1 ? .lesquelles(f.id) : .pourquoi(p.id) }
    }

    func plusTard(_ c: AFaire) {
        withAnimation(mouvement(.glisse)) {
            dos = nil
            remis.removeAll { $0 == c.id }
            remis.append(c.id)
        }
    }

    /// « Laquelle vous manque ? » : il en montre une, et dit pourquoi.
    func demanderPourquoi(_ p: Paiement.ID) {
        motif = nil
        withAnimation(mouvement(.glisse)) { dos = .pourquoi(p) }
    }

    func retourner() {
        motif = nil
        withAnimation(mouvement(.glisse)) { dos = nil }
    }

    /// Le bouton foncé de la petite carte.
    func ouvrir(_ c: AFaire) {
        switch c.quoi {
        case .papiers(let f):
            if f.nature == .releve, let p = f.paiements.first { return choisir(.fichiers, pour: .papier(p.id)) }
            aller(.cartes)
        case .question, .heures: aller(.cartes)
        case .lettre(let s): eclairer(.signature(s.id))
        case .annee: ouvrir(.annee, dans: .achats)
        }
    }

    /// « Je ne l'ai pas », depuis la petite carte.
    func refuser(_ c: AFaire) {
        guard let clef = plusAncien(c) else {
            aller(.cartes)
            return jeNeLaiPas(c)
        }
        // Une seule : il dit pourquoi sur place. Plusieurs : il les a toutes sous les yeux, chez leur fournisseur.
        if let p = c.paiement, c.chez?.paiements.count == 1 { montrer(.sansPapier(p.id)) } else { ouvrir(chez: clef) }
    }

    /// Touchée, la petite carte s'ouvre en grand.
    func agrandir(_ c: AFaire) {
        if let clef = plusAncien(c) { ouvrir(chez: clef) } else { aller(.cartes) }
    }

    /// Les cartes sont celles du mois. Un papier d'avant n'en a pas : c'est la page de son fournisseur qui répond.
    private func plusAncien(_ c: AFaire) -> String? {
        guard let f = c.chez, let p = c.paiement else { return nil }
        if let clef = prise.chez { return clef }
        return mois?.fournisseurs.contains { $0.paiements.contains { $0.id == p.id } } == true ? nil : f.clef
    }

    /// La page d'un fournisseur. S'il en vient, il la retrouve.
    func ouvrir(chez clef: String) {
        if chemins[.achats]?.last == .fournisseur(clef) { aller(.pochette(.achats)) } else { ouvrir(.fournisseur(clef), dans: .achats) }
    }

    // MARK: Les pastilles

    /// Ce qui manque dans une pochette : le nombre de sa pastille. Achats compte aussi le reste de l'année.
    func manquent(_ p: Pochette) -> Int {
        let duMois = mois?.fournisseurs ?? []
        return switch p {
        case .releves: duMois.filter { $0.nature.duMois }.reduce(0) { $0 + $1.manquants.count }
        case .achats: duMois.filter { $0.nature.estAchat }.reduce(0) { $0 + $1.manquants.count } + (bilan?.aEnvoyer ?? 0)
        case .documents: duMois.filter { $0.nature == .document }.reduce(0) { $0 + $1.manquants.count } + (voitTout ? aSigner.count : 0)
        case .cabinet: nonLus + (mois?.questionOuverte == true ? 1 : 0)
        }
    }
}
