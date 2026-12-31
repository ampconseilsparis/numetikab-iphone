import Foundation
import Noyau
import SwiftUI

/// Les messages : ceux que le cabinet envoie à cet iPhone, et ceux que l'iPhone garde lui-même.
extension Espace {
    // MARK: Sortir, revenir

    func sortir() {
        sortie = .now
        guard !fige, file.enAttente > 0 else { return }
        services.finir { [weak self] in await self?.finirDePartir() }
    }

    func rentrer() {
        guard let depuis = sortie else { return }
        sortie = nil
        // Le cabinet a pu lui rouvrir la porte entre-temps.
        if porte == .fermee { return changerAdresse() }
        // Son rappel a pu passer entre-temps : il se repose.
        rappelPose = nil
        // Longtemps de côté : l'application redemande qui est là, puis elle ouvre la page.
        if -depuis.timeIntervalSinceNow > 300 { verrouiller() }
        suivreAvis()
        poserRappel()
        Task { await rafraichir() }
    }

    // MARK: Un message arrive

    /// Il vient de toucher un message. `photo` : « Prendre en photo », sans même ouvrir la liste.
    public func toucher(_ a: Avis, photo: Bool = false) {
        touche = (a, photo)
        suivreAvis()
    }

    /// Ce qu'il peut demander sans ouvrir la liste : un appui long sur l'icône, Siri, le bouton Action.
    public nonisolated enum Raccourci: String, Sendable { case photo, fichier, question }

    public func prendre(_ r: Raccourci) {
        raccourci = r
        suivreAvis()
    }

    private func suivre(_ r: Raccourci) {
        guard porte == .ouverte, etat == .pret, sortie == nil else { return }
        raccourci = nil
        guard !retient else { return }
        if lampe != nil { eteindre() }
        montrer(nil)
        withAnimation(mouvement(.glisse)) { onglet = r == .question ? .questions : .factures }
        switch r {
        case .photo: photographier(.papier(nil))
        case .fichier: choisir(.fichiers, pour: .papier(nil))
        case .question: break
        }
    }

    /// Ouvre ce dont parle le message, une fois la porte passée et les papiers arrivés.
    func suivreAvis() {
        if let r = raccourci { return suivre(r) }
        guard let (a, photo) = touche, porte == .ouverte, etat == .pret, sortie == nil else { return }
        if let id = a.societe, id != societe?.id {
            guard let autre = accueil?.societes.first(where: { $0.id == id }) else {
                touche = nil
                return
            }
            return changerSociete(autre)
        }
        touche = nil
        // Ce qu'il a en main attend sa réponse : ça passe d'abord.
        guard !retient else { return }
        if lampe != nil { eteindre() }
        montrer(nil)
        withAnimation(mouvement(.glisse)) {
            onglet = switch a.sorte {
            case .reponse: .questions
            case .tva where rubriques.contains(.argent): .argent
            default: .factures
            }
            chemins[onglet] = []
        }
        if let id = a.paiement, let f = mois?.aEnvoyer.first(where: { $0.paiements.contains { $0.id == id } }) { ouvrir(.fournisseur(f.id)) }
        if photo { photographier(.papier(a.paiement)) }
    }

    /// Un message arrive alors qu'il est dans l'application : la liste se recharge, et le robot le dit. Faux s'il faut quand même le bandeau de l'iPhone.
    public func recevoir(_ a: Avis) -> Bool {
        guard porte == .ouverte, ici(a.societe) else { return false }
        Task {
            await rafraichir()
            if lampe == nil, let mot = Paroles.arrive(a.sorte) { dire(mot, pendant: 4.2) }
        }
        return true
    }

    // MARK: L'adresse de cet iPhone

    /// Apple vient de la donner.
    public func noterAdresse(_ a: AdresseIphone) {
        adresse = a
        donnerAdresse()
    }

    /// Le cabinet la garde tant que l'accès est ouvert. Si elle n'arrive pas, elle repart à la prochaine ouverture.
    func donnerAdresse() {
        guard let adresse, adresse != adresseDonnee, connu, etat == .pret else { return }
        adresseDonnee = adresse
        Task {
            do { try await source.joindre(adresse) } catch { adresseDonnee = nil }
        }
    }

    // MARK: La permission

    /// Ce que dit la ligne du rappel : son jour, ou que l'iPhone le bloque.
    var rappelEcrit: String { bloque ? Textes.Rappels.bloque : Textes.Rappels.nom(rappel) }
    var bloque: Bool { permis == false && rappel != .jamais }
    /// Le message de la veille peut encore lui arriver.
    func previent(_ jour: Jour) -> Bool { rappel != .jamais && permis != false && jour.depuis(aujourdhui) > 1 }

    func lirePermis() async {
        guard !fige else { return }
        let avant = permis
        permis = await services.permis()
        // Il revient des réglages : le rappel peut enfin se poser.
        guard avant == false, permis == true else { return }
        rappelPose = nil
        poserRappel()
    }

    /// Son premier papier est parti : c'est le moment de lui demander quand le lui rappeler. Une seule fois.
    func proposerRappel() {
        guard !fige, let reserve, !reserve.rappelPropose else { return }
        Task {
            // La liste revient d'abord, avec une ligne de moins.
            try? await Task.sleep(for: .seconds(1.2))
            guard await services.permis() == nil, porte == .ouverte, lampe == nil, panneau == nil else { return }
            reserve.proposerRappel()
            montrer(.rappel)
        }
    }
}
