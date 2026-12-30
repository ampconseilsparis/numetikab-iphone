import Foundation
import Noyau
import SwiftUI

/// Entrer, et fermer son accès.
extension Espace {
    var mailValable: Bool { Self.estAdresse(mail) }

    static func estAdresse(_ texte: String) -> Bool {
        let bouts = texte.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "@", omittingEmptySubsequences: false)
        return bouts.count == 2 && !bouts[0].isEmpty && bouts[1].contains(".") && !bouts[1].hasPrefix(".") && !bouts[1].hasSuffix(".")
    }

    func recevoirCode() async {
        guard mailValable, !occupe else { return }
        let adresse = mail.trimmingCharacters(in: .whitespaces)
        if versExemple(adresse) { return }
        occupe = true
        defer { occupe = false }
        do {
            try await source.envoyerCode(adresse)
            refus = nil
            code = ""
            withAnimation(mouvement(.glisse)) { porte = .code(adresse) }
        } catch {
            refus = .horsLigne
            dire(Paroles.pasParti)
        }
    }

    /// Le sixième chiffre envoie tout seul.
    func essayerCode() async {
        guard case .code(let adresse) = porte, code.count == 6, !occupe else { return }
        occupe = true
        defer { occupe = false }
        do throws(Refus) {
            try await source.entrer(adresse, code: code)
            refus = nil
            reussites += 1
            withAnimation(mouvement(.glisse)) { porte = .confirmer }
            // Le cabinet ne donne ses comptes qu'une fois son visage reconnu : on ne l'attend pas ici.
            if etat != .pret { Task { await charger() } }
        } catch {
            code = ""
            withAnimation(mouvement(.glisse)) { refus = error }
        }
    }

    func renvoyerCode(_ adresse: String) async {
        occupe = true
        defer { occupe = false }
        code = ""
        do {
            try await source.envoyerCode(adresse)
            withAnimation(mouvement(.glisse)) { refus = nil }
        } catch {
            dire(Paroles.pasParti)
        }
    }

    func changerAdresse() {
        code = ""
        refus = nil
        withAnimation(mouvement(.glisse)) { porte = .mail }
    }

    public func entrer() async {
        guard !occupe else { return }
        occupe = true
        defer { occupe = false }
        guard await services.reconnaitre() else { return }
        if etat != .pret { await charger() }
        // Le cabinet vient peut-être de dire que cet accès est fermé.
        guard porte == .confirmer else { return }
        reussites += 1
        revient = false
        withAnimation(mouvement(.glisse)) { porte = .ouverte }
        poserRappel()
        suivreAvis()
        // Il finissait une photo, ou il vient d'en demander une : elle l'attend sous la lampe.
        if lampe == nil, !reprendrePile() { dire(Paroles.entre(prenom)) }
        Task { await rattraper() }
    }

    /// L'application est restée longtemps de côté : elle redemande qui est là.
    func verrouiller() {
        guard porte == .ouverte else { return }
        taches[.viseur]?.cancel()
        appareil.fermer()
        revient = true
        // Ce qu'il a en main attend sa réponse : il la donnera en revenant.
        if !retient { lampe = nil } else if prise.ouverte { passer(.enMain) }
        panneau = nil
        porte = .confirmer
    }

    func fermerAcces(partout: Bool) async {
        occupe = true
        defer { occupe = false }
        do {
            try await source.fermerAcces(partout: partout)
            withAnimation(mouvement(.glisse)) {
                oublier()
                // Fermé seulement ici, l'accès se rouvre avec l'adresse mail.
                porte = partout ? .fermee : .mail
            }
            dire(Paroles.ferme())
        } catch {
            dire(Paroles.pasParti)
        }
    }

    /// Le cabinet a fermé cet accès : l'application s'efface, et le dit.
    func refermer() {
        // Dit deux fois, il ne s'efface qu'une.
        guard porte != .fermee else { return }
        withAnimation(mouvement(.glisse)) {
            oublier()
            porte = .fermee
        }
        dire(Paroles.ferme())
        Task { await source.oublier() }
    }

    /// Plus rien des comptes ne reste dans l'application.
    private func oublier() {
        // Fermé avant même d'avoir pu lire son nom : il est aussi sur l'iPhone.
        fermePar = cabinet.isEmpty ? reserve?.ici?.cabinet ?? "" : cabinet
        vider()
        taches[.reprise]?.cancel()
        taches[.reprise] = nil
        accueil = nil
        societe = nil
        onglet = .factures
        file = FileEnvoi()
        attente = [:]
        carnet = []
        reserve?.vider()
        rappel = .lundi
        retirerRappel()
        touche = nil
        raccourci = nil
        adresseDonnee = nil
        mail = ""
        code = ""
    }
}
