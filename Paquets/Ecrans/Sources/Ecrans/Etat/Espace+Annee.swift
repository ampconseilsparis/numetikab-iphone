import CryptoKit
import Foundation
import Noyau
import SwiftUI

/// Les gestes de l'année : un mail, un fichier, deux chiffres.
extension Espace {
    /// Le mail tout prêt d'un geste.
    func courriel(_ g: Geste) -> Courriel {
        Courriel(a: g.mail ?? g.destinataire ?? g.nom, objet: g.objet ?? "", corps: [
            Textes.Bilan.bonjourMail, g.corps, Textes.Bilan.repondre(societe?.adressePapiers ?? ""), signature,
        ].compactMap { $0 }.joined(separator: "\n\n"))
    }

    func ecrire(_ g: Geste) async {
        guard await services.ecrire(courriel(g)) else { return }
        noter(g, .demande)
        dire(Paroles.demande(seul: arriveSeul))
        await refermerGeste(g)
    }

    /// Première fois : ce qu'on y perd. Deuxième fois : c'est fait.
    func passerOutre(_ g: Geste) async {
        guard force == g.id else {
            withAnimation(mouvement(.glisse)) { force = g.id }
            return
        }
        if g.genre == .chiffres { repondreChiffres(g) } else { noter(g, .force) }
        dire(Paroles.continueSans(collaborateur))
        await refermerGeste(g)
    }

    func noter(_ g: Geste, _ suite: Geste.Suite) {
        withAnimation(mouvement(.route)) { repondre(.geste(id: g.id, etat: suite)) }
    }

    /// Le mail n'est pas parti, ou il s'en occupe finalement : le geste revient dans ce qu'il reste à faire.
    func seRaviser(_ g: Geste) {
        noter(g, .reprend)
        force = nil
        mot = nil
    }

    func sePasserDesPetits() {
        withAnimation(mouvement(.route)) { repondre(.sansPetits(annee: bilan?.annee)) }
        dire(Paroles.merci)
    }

    private func refermerGeste(_ g: Geste) async {
        await patienter(0.7)
        // La page d'un fournisseur reste s'il lui en manque encore : celles du mois.
        let fini = page == .geste(g.id) || (page == .fournisseur(g.clef) && (chez(g.clef)?.manquent ?? 0) == 0)
        if fini, let pochette { withAnimation(mouvement(.glisse)) { _ = chemins[pochette]?.popLast() } }
        force = nil
    }

    // MARK: Les deux chiffres

    func donnerChiffres(_ g: Geste) async {
        guard stock != nil else {
            champ = .stock
            return dire(Paroles.stockManque)
        }
        guard caisse != nil else {
            champ = .caisse
            return dire(Paroles.caisseManque)
        }
        champ = nil
        repondreChiffres(g)
        reussites += 1
        dire(Paroles.merci)
        await refermerGeste(g)
    }

    /// Un chiffre repris de l'an dernier part vide : le cabinet sait qu'il reste à vérifier.
    private func repondreChiffres(_ g: Geste) {
        rouverts.remove(g.id)
        withAnimation(mouvement(.route)) {
            repondre(.chiffres(annee: bilan?.annee, stock: repris.contains(.stock) ? nil : stock, caisse: repris.contains(.caisse) ? nil : caisse))
        }
    }

    /// Le client écrit : ce chiffre est le sien.
    func ecrit(_ champ: ChampChiffre) {
        guard repris.remove(champ) != nil, repris.isEmpty else { return }
        withAnimation(mouvement(.glisse)) { force = nil }
    }

    /// « Je ne sais pas » : on reprend l'an dernier, en disant ce que ça change.
    func reprendreAnDernier(_ g: Geste) {
        withAnimation(mouvement(.glisse)) {
            champ = nil
            if stock == nil {
                stock = bilan?.stockPrecedent
                repris.insert(.stock)
            }
            if caisse == nil {
                caisse = bilan?.caissePrecedente
                repris.insert(.caisse)
            }
            force = g.id
        }
    }

    /// « Donner mes chiffres » : ce qu'il a écrit lui-même reste.
    func redonnerChiffres(_ g: Geste? = nil) {
        withAnimation(mouvement(.glisse)) {
            force = nil
            if repris.contains(.stock) { stock = nil }
            if repris.contains(.caisse) { caisse = nil }
            repris = []
            if let g {
                rouverts.insert(g.id)
                recalculer()
            }
            champ = stock == nil ? .stock : caisse == nil ? .caisse : nil
        }
    }

    /// La photo de sa liste part au cabinet, et son total s'écrit tout seul.
    func lireStock(_ cliches: [Cliche]) async {
        let id = prise.id, geste = bilan?.gestes.first { $0.genre == .chiffres }?.id
        let parti = await envoyer(cliches.map { Piece($0) }, geste: geste)
        guard estLa(id) else { return }
        prise.tenues = []
        garderPile()
        if parti.recus.isEmpty, parti.attendent == 0, let raison = parti.refus.first { return passer(.refus(raison)) }
        suivante(vite: true)
        guard let montant = cliches.compactMap(\.lecture.montant).last else { return dire(Paroles.stockManque) }
        stock = montant
        ecrit(.stock)
        champ = nil
        dire(Paroles.stockLu(montant))
    }

    // MARK: Un fichier entier

    func lireFichier(_ g: Geste, _ cliches: [Cliche]) async {
        let lisibles = cliches.filter { $0.refus == nil }
        guard !lisibles.isEmpty else { return passer(.refus(cliches.first?.refus ?? .vide)) }
        lecture = nil
        eclairer(.fichier(g.id))
        let parti = await envoyer(lisibles.map { Piece($0, genre: .annee) }, geste: g.id)
        guard lampe == .fichier(g.id) else { return }
        let lus = parti.recus.compactMap { $0.recu.fichier }
        guard let premier = lus.first else {
            if parti.attendent > 0 {
                terminerGeste()
                return dire(Paroles.garde(parti.attendent, reseau: reseau), pendant: 4.2)
            }
            eteindre()
            return conclure(parti)
        }
        let lu = lus.dropFirst().reduce(premier, +)
        // Il est arrivé, mais personne ne l'a encore lu : on n'annonce aucun compte.
        guard lu.lues > 0 else {
            reussites += 1
            terminerGeste()
            return dire(Paroles.fichierArrive, pendant: 4.2)
        }
        await cocher(lu, g.id)
    }

    /// Les factures se cochent une par une. Un gros fichier ne prend pas plus de temps qu'un petit.
    private func cocher(_ fichier: FichierLu, _ id: Geste.ID) async {
        lecture = LectureFichier(fichier: fichier)
        let pas = fige ? fichier.lues : max(1, fichier.lues / 40)
        await patienter(0.65)
        while lampe == .fichier(id), let l = lecture, !l.finie {
            withAnimation(mouvement(.bref)) { lecture?.cochees = min(fichier.lues, l.cochees + pas) }
            await patienter(0.055)
        }
        if lecture != nil { reussites += 1 }
    }

    /// « Continuer », après la lecture : retour à la route de l'année.
    func terminerFichier() {
        let n = lecture?.fichier.nouvelles ?? 0
        terminerGeste()
        dire(n > 1 ? Paroles.dUnCoup(n) : n == 1 ? Paroles.merci : Paroles.dejaRecue)
    }

    /// Son fichier est lu. Si le geste est réglé, on retrouve la route de l'année.
    func terminerGeste() {
        eteindre()
        suivante(vite: true)
        proposerRappel()
    }

    /// Une réponse vient d'arriver, ou son fichier est rangé en entier : on dit de qui.
    func annoncer(depuis avant: BilanEnCours?) {
        guard let bilan, let avant else { return }
        for g in bilan.gestes where g.etat == .recu {
            let etat = avant.gestes.first { $0.id == g.id }?.etat
            guard etat == .demande || etat == .lecture else { continue }
            reussites += 1
            return dire(etat == .demande ? Paroles.aRepondu(g.destinataire ?? g.nom) : Paroles.toutRange(g))
        }
    }
}

/// L'empreinte d'un fichier : deux originaux identiques ont la même. Un gros fichier se lit au fil de l'eau, sans être recopié.
enum Empreinte {
    static func de(_ morceaux: Data...) -> String {
        var lecture = SHA256()
        for m in morceaux { lecture.update(data: m) }
        return lecture.finalize().map { String($0 >> 4, radix: 16) + String($0 & 15, radix: 16) }.joined()
    }
}
