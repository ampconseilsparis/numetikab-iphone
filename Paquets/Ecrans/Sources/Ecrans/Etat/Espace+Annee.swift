import CryptoKit
import Foundation
import Noyau
import SwiftUI

/// Les gestes de l'année : un mail, un fichier, deux chiffres.
extension Espace {
    /// Le mail tout prêt d'un geste.
    func courriel(_ g: Geste) -> Courriel {
        Courriel(a: g.destinataire ?? g.nom, objet: g.objet ?? "", corps: [
            Textes.Bilan.bonjourMail, g.corps ?? "", Textes.Bilan.repondreA + " " + (societe?.adressePapiers ?? ""), signature,
        ].joined(separator: "\n\n"))
    }

    func ecrire(_ g: Geste) async {
        guard await services.ecrire(courriel(g)) else { return }
        noter(g, .demande)
        dire(Paroles.demande(g.destinataire ?? g.nom))
        await refermerGeste(g)
    }

    /// Première fois : ce qu'on y perd. Deuxième fois : c'est fait.
    func passerOutre(_ g: Geste) async {
        guard force == g.id else {
            withAnimation(mouvement(.glisse)) { force = g.id }
            return
        }
        if g.genre == .chiffres {
            try? await source.chiffres(stock: nil, caisse: nil)
        }
        noter(g, .force)
        dire(Paroles.continueSans(collaborateur))
        await refermerGeste(g)
    }

    func donnerChiffres(_ g: Geste) async {
        guard let stock else {
            champ = .stock
            return dire(Paroles.stockManque)
        }
        guard let caisse else {
            champ = .caisse
            return dire(Paroles.caisseManque)
        }
        champ = nil
        noter(g, .recu)
        reussites += 1
        dire(Paroles.merci)
        try? await source.chiffres(stock: stock, caisse: caisse)
        await refermerGeste(g)
    }

    /// « Je ne sais pas » : on reprend l'an dernier, en disant ce que ça change.
    func reprendreAnDernier(_ g: Geste) {
        withAnimation(mouvement(.glisse)) {
            champ = nil
            stock = stock ?? bilan?.stockPrecedent
            caisse = caisse ?? bilan?.caissePrecedente
            force = g.id
        }
    }

    /// « Donner mes chiffres » : on reprend la page là où elle était, sans rien effacer.
    func redonnerChiffres(_ g: Geste? = nil) {
        withAnimation(mouvement(.glisse)) {
            force = nil
            if stock == bilan?.stockPrecedent { stock = nil }
            if caisse == bilan?.caissePrecedente { caisse = nil }
            if let g { bilan?.noter(nil, pour: g.id) }
            champ = stock == nil ? .stock : caisse == nil ? .caisse : nil
        }
    }

    func sePasserDesPetits() {
        withAnimation(mouvement(.route)) { bilan?.petits = nil }
        dire(Paroles.merci)
        Task { try? await source.sePasserDesPetitsTickets() }
    }

    func noter(_ g: Geste, _ etat: Geste.Etat) {
        withAnimation(mouvement(.route)) { bilan?.noter(etat, pour: g.id, a: horloge()) }
        if g.genre != .chiffres { Task { try? await source.noter(g.id, etat) } }
    }

    private func refermerGeste(_ g: Geste) async {
        await patienter(0.7)
        if page == .geste(g.id) { withAnimation(mouvement(.glisse)) { _ = chemins[onglet]?.popLast() } }
        force = nil
    }

    // MARK: Un fichier entier

    func lireFichier(_ g: Geste, _ fichier: Data) async {
        do {
            lecture = nil
            eclairer(.fichier(g.id))
            let lu = try await source.lireFichier(g.id, fichier)
            lecture = LectureFichier(fichier: lu)
            await patienter(0.65)
            while let l = lecture, !l.finie {
                withAnimation(mouvement(.bref)) { lecture?.cochees = fige ? l.fichier.lues : l.cochees + 1 }
                await patienter(0.055)
            }
            guard lecture != nil else { return }
            reussites += 1
            noter(g, .recu)
        } catch {
            eteindre()
            dire(Paroles.refuse(.illisible))
        }
    }

    /// « Continuer », après la lecture : retour à la route de l'année.
    func terminerFichier() {
        let n = lecture?.fichier.nouvelles ?? 0
        terminerGeste()
        dire(Paroles.dUnCoup(n))
    }

    /// Le geste est fait : on éteint la lampe, et on retrouve la route de l'année.
    func terminerGeste() {
        eteindre()
        withAnimation(mouvement(.glisse)) {
            if case .geste? = page { _ = chemins[onglet]?.popLast() }
        }
    }

    // MARK: La liste de stock

    func lireStock(_ c: Cliche) async {
        await patienter(1.1)
        let geste = bilan?.gestes.first { $0.genre == .chiffres }
        eteindre()
        guard let montant = c.lecture.montant else { return dire(Paroles.stockManque) }
        stock = montant
        champ = nil
        if geste != nil { dire(Paroles.stockLu(montant)) }
    }

    /// Une réponse vient d'arriver : on dit de qui.
    func annoncer(depuis avant: BilanEnCours?) {
        guard let bilan, let avant else { return }
        let arrives = bilan.gestes.filter { g in g.etat == .recu && avant.gestes.first { $0.id == g.id }?.etat == .demande }
        guard let g = arrives.first else { return }
        reussites += 1
        dire(Paroles.aRepondu(g.destinataire ?? g.nom))
    }
}

/// L'empreinte d'un fichier : deux originaux identiques ont la même.
enum Empreinte {
    static func de(_ fichier: Data) -> String {
        SHA256.hash(data: fichier).map { String($0 >> 4, radix: 16) + String($0 & 15, radix: 16) }.joined()
    }
}
