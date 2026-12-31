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

    /// Les paiements dont il montre le papier, tant qu'il manque : la ligne touchée, ou ceux qu'il a promis.
    var vises: [Paiement.ID] {
        var touches = promis
        if case .papier(let p?) = prise.but { touches = [p] }
        return touches.filter(manque)
    }

    func manque(_ p: Paiement.ID) -> Bool { fournisseur(de: p).map { $0.1.etat == nil } ?? false }

    /// La carte posée sur l'appareil photo : le papier qu'il s'apprête à montrer, sinon la première du jeu.
    var carteDevant: AFaire? {
        guard let vise = vises.first, let (f, p) = fournisseur(de: vise) else { return jeu.first }
        var seule = f
        seule.paiements = [p]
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
        aller(.cartes)
        jeNeLaiPas(c)
    }

    // MARK: Les traits de la pochette Achats

    /// Un paiement du mois et son papier, ou un papier arrivé sans paiement en face.
    struct Achat: Hashable, Identifiable {
        var id: String
        var nom: String
        var nature: Nature
        var jour: Jour?
        var montant: Montant?
        var moyen: String?
        var etat: EtatPaiement?
        var papier: Papier?
        var ou = ""
        var mot: String?

        /// Il faut encore le montrer.
        var aEnvoyer: Bool { etat == nil && papier == nil }
    }

    /// Ses propres factures, quand il en a envoyé. Ce ne sont pas des achats : elles se retrouvent au bout de la liste.
    var ventes: [Achat] {
        papiers.filter { Pochette($0.nature) == .achats && $0.sens == .vente }.sorted { $0.jour > $1.jour }.map { Achat($0) }
    }

    /// Tous les achats, du plus ancien au plus récent : ceux du mois demandé, et ce qui est arrivé en plus.
    var achats: [Achat] {
        var lignes: [Achat] = [], ranges: Set<Papier.ID> = []
        for f in mois?.fournisseurs ?? [] where f.nature.estAchat {
            for p in f.paiements {
                var a = Achat(id: p.id, nom: f.nom, nature: f.nature, jour: p.jour, montant: p.montant, moyen: p.moyen, etat: p.etat, ou: f.ou, mot: f.mot)
                if case .recu(let id)? = p.etat {
                    ranges.insert(id)
                    a.papier = papier(id)
                }
                lignes.append(a)
            }
        }
        for p in papiers where Pochette(p.nature) == .achats && p.sens == .achat && !ranges.contains(p.id) { lignes.append(Achat(p)) }
        return lignes.sorted { ($0.jour ?? aujourdhui) < ($1.jour ?? aujourdhui) }
    }

    /// Ce qui a été payé et dont la facture n'est pas arrivée.
    var sansFacture: Montant {
        (mois?.fournisseurs ?? []).filter { $0.nature.estAchat }.compactMap(\.montantManquant).reduce(.zero, +)
    }

    /// Ce qui manque dans une pochette : le nombre de sa pastille.
    func manquent(_ p: Pochette) -> Int {
        let dus = mois?.fournisseurs ?? []
        return switch p {
        case .releves: dus.filter { $0.nature.duMois }.reduce(0) { $0 + $1.manquants.count }
        case .achats: dus.filter { $0.nature.estAchat }.reduce(0) { $0 + $1.manquants.count }
        case .documents: dus.filter { $0.nature == .document }.reduce(0) { $0 + $1.manquants.count } + (voitTout ? aSigner.count : 0)
        case .cabinet: nonLus + (mois?.questionOuverte == true ? 1 : 0)
        }
    }
}

extension Espace.Achat {
    /// Un papier arrivé sans paiement en face.
    init(_ p: Papier) {
        self.init(id: "papier-" + p.id, nom: p.fournisseur, nature: p.nature, jour: p.jour, montant: p.montant, etat: .recu(papier: p.id), papier: p)
    }
}
