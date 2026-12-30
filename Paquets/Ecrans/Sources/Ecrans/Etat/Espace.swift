import Foundation
import Noyau
import Observation
import SwiftUI

/// Tout ce que l'application sait et montre en ce moment. Les écrans le lisent, les gestes le changent ici.
@Observable
public final class Espace {
    enum Etat: Hashable {
        case ouvre, pret, panne
    }

    // MARK: Ce que dit le cabinet

    var etat = Etat.ouvre
    var accueil: Accueil?
    var societe: Societe?
    var mois: MoisEnCours?
    var bilan: BilanEnCours?
    var papiers: [Papier] = []
    var documents = Documents.aucun
    var messages: [Message] = []
    var idees: [String] = []
    var rappel = Rappel.lundi

    // MARK: Où on est

    public internal(set) var porte: Porte
    var onglet = Onglet.factures
    var volet = Volet.aEnvoyer
    var chemins: [Onglet: [Page]] = [:]
    var panneau: Panneau?
    var lampe: Lampe?
    var prise = Prise(but: .papier(nil))
    /// Une phrase qui passe devant celle de l'écran, deux secondes et demie.
    var mot: Parole?
    /// Où regardent les yeux : vers le doigt.
    var regard = Regard.droit

    // MARK: Ce qui est en cours

    var reseau = true
    var file = FileEnvoi()
    /// Les papiers qui viennent d'arriver : leurs diodes brillent.
    var neufs = 0
    /// Où étaient ceux qu'on a retrouvés.
    var retrouves: [Paiement.ID: String] = [:]
    var cherche = false
    var recherche = ""
    /// Le geste pour lequel l'avertissement est affiché.
    var force: Geste.ID?
    var stock: Montant?
    var caisse: Montant?
    var champ: ChampChiffre?
    var lecture: LectureFichier?
    var question = ""
    var attendReponse = false
    var mail = ""
    var code = ""
    var refus: Refus?
    var occupe = false
    /// Le cabinet dont l'accès vient d'être fermé.
    var fermePar = ""
    /// Cette personne est déjà entrée : son visage suffit, sans rien toucher.
    var revient = false
    /// Ce que le client répond à « je ne l'ai pas », tant qu'il hésite.
    var motif: Motif?
    /// L'application est ouverte depuis une autre, par « Partager ».
    var partage: Partage?
    /// Chaque réussite se sent dans la main.
    var reussites = 0
    var essaiPhoto = 0
    /// La liste de l'iPhone à ouvrir : ses photos, ou ses fichiers.
    var selecteur: Selecteur?

    @ObservationIgnored let source: any Source
    @ObservationIgnored public let appareil: any Appareil
    @ObservationIgnored let services: Services
    @ObservationIgnored let horloge: () -> Moment
    /// Pour photographier un écran : rien ne bouge, rien ne s'efface.
    @ObservationIgnored let fige: Bool
    @ObservationIgnored var taches: [Tache: Task<Void, Never>] = [:]
    /// Le papier dont on parle : le client doit montrer son paiement, ou dire ce qu'il en fait.
    @ObservationIgnored var enMain: Cliche?
    /// Les originaux qui attendent le réseau.
    @ObservationIgnored var attente: [Envoi.ID: Depot] = [:]

    enum Tache: Hashable { case mot, regard, viseur, suivi(Papier.ID), fiche }

    /// Comment quitter la petite fenêtre de partage.
    struct Partage {
        var revenir: () -> Void
        var ouvrir: () -> Void
    }

    public init(
        source: any Source, appareil: any Appareil, services: Services, porte: Porte = .mail, fige: Bool = false,
        horloge: @escaping () -> Moment = { .maintenant }
    ) {
        revient = porte == .confirmer
        self.source = source
        self.appareil = appareil
        self.services = services
        self.porte = porte
        self.fige = fige
        self.horloge = horloge
    }

    // MARK: Charger

    /// Tant que l'application est là : charger si la personne est connue, puis écouter le cabinet.
    func vivre() async {
        if etat != .pret, porte == .ouverte || porte == .confirmer { await charger() }
        await ecouter()
    }

    /// Le cabinet ne répond pas : on retente toutes les minutes, sans rien demander.
    func reessayer() async {
        while etat == .panne {
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled else { return }
            await charger()
        }
    }

    /// Au retour dans l'application.
    func rafraichir() async {
        guard porte == .ouverte else { return }
        await charger()
        await rattraper()
    }

    public func changerReseau(_ present: Bool) {
        guard present != reseau else { return }
        withAnimation(mouvement(.glisse)) { reseau = present }
        if present { Task { await rattraper() } }
    }

    /// À l'ouverture, puis à chaque retour dans l'application.
    public func charger() async {
        do {
            async let a = source.accueil(), m = source.manque(), p = source.papiers(), d = source.documents(), c = source.conversation()
            let (accueil, manque, papiers, documents, conversation) = try await (a, m, p, d, c)
            self.accueil = accueil
            societe = accueil.societes.first { $0.id == societe?.id } ?? accueil.societes.first
            rappel = accueil.rappel
            prendre(manque)
            self.papiers = papiers
            self.documents = documents
            messages = conversation.messages
            idees = conversation.idees
            etat = .pret
        } catch {
            if etat != .pret { etat = .panne }
        }
    }

    /// Écoute le cabinet tant que l'application est ouverte.
    public func ecouter() async {
        for await manque in await source.nouvelles() {
            let avant = bilan
            prendre(manque)
            annoncer(depuis: avant)
        }
    }

    private func prendre(_ m: Manque) {
        mois = m.mois
        bilan = m.bilan
    }

    // MARK: Ce que les écrans demandent souvent

    var aujourdhui: Jour { horloge().jour }
    var prenom: String { accueil?.personne.prenom ?? "" }
    var collaborateur: String { accueil?.cabinet.collaborateur ?? "" }
    var cabinet: String { accueil?.cabinet.nom ?? "" }
    /// Certaines personnes envoient les factures sans voir les documents.
    var voitTout: Bool { societe?.droits != .factures }

    var chemin: [Page] { chemins[onglet] ?? [] }
    var page: Page? { chemin.last }

    func fournisseur(_ id: Fournisseur.ID) -> Fournisseur? { mois.flatMap { Regroupement.ranger($0.fournisseurs).first { $0.id == id } } }
    func fournisseur(de paiement: Paiement.ID) -> (Fournisseur, Paiement)? {
        guard let mois else { return nil }
        for f in mois.fournisseurs {
            if let p = f.paiements.first(where: { $0.id == paiement }) { return (f, p) }
        }
        return nil
    }
    func geste(_ id: Geste.ID) -> Geste? { bilan?.gestes.first { $0.id == id } }
    func papier(_ id: Papier.ID) -> Papier? { papiers.first { $0.id == id } }

    // MARK: Aller et venir

    func ouvrir(_ p: Page) {
        withAnimation(mouvement(.glisse)) { chemins[onglet, default: []].append(p) }
        mot = nil
    }

    func revenir() {
        withAnimation(mouvement(.glisse)) {
            _ = chemins[onglet]?.popLast()
            force = nil
            champ = nil
        }
        mot = nil
    }

    func montrer(_ p: Panneau?) {
        withAnimation(mouvement(.glisse)) { panneau = p }
        motif = nil
        cherche = false
        mot = nil
    }

    func eclairer(_ l: Lampe) {
        withAnimation(mouvement(.glisse)) {
            lampe = l
            panneau = nil
        }
        mot = nil
    }

    /// Referme la lampe et ramène la feuille.
    func eteindre() {
        if let partage { return partage.revenir() }
        taches[.viseur]?.cancel()
        if lampe == .prise { appareil.fermer() }
        withAnimation(mouvement(.glisse)) { lampe = nil }
        mot = nil
        lecture = nil
        neufs = 0
        refermerFicheReglee()
    }

    /// Une autre société de la même personne : tout se recharge.
    func changerSociete(_ s: Societe) {
        guard s.id != societe?.id else { return }
        societe = s
        chemins = [:]
        montrer(nil)
        Task {
            await source.choisir(s.id)
            await charger()
        }
    }

    /// Une phrase qui passe, puis s'efface.
    func dire(_ p: Parole, pendant secondes: Double = 2.6) {
        mot = p
        taches[.mot]?.cancel()
        guard !fige else { return }
        taches[.mot] = Task {
            try? await Task.sleep(for: .seconds(secondes))
            if !Task.isCancelled { mot = nil }
        }
    }

    /// Les yeux vont vers le doigt, puis reviennent.
    func regarder(_ p: CGPoint?) {
        taches[.regard]?.cancel()
        guard let p else {
            taches[.regard] = Task {
                try? await Task.sleep(for: .seconds(1.2))
                if !Task.isCancelled { regard = .droit }
            }
            return
        }
        let vers = Regard(min(5, max(-4, Int(((p.x - 87) / 52).rounded()))), min(5, max(-3, Int(((p.y - 135) / 90).rounded()))))
        if vers != regard { regard = vers }
    }

    func mouvement(_ a: Animation) -> Animation? { fige ? nil : a }

    func patienter(_ secondes: Double) async {
        guard !fige else { return }
        try? await Task.sleep(for: .seconds(secondes))
    }

    /// Une fiche dont tout est réglé se referme seule, après l'avoir montré.
    func refermerFicheReglee() {
        guard onglet == .factures, case .fournisseur(let id)? = page, let f = fournisseur(id), f.manquants.isEmpty, !fige else { return }
        taches[.fiche] = Task {
            await patienter(0.7)
            guard !Task.isCancelled, page == .fournisseur(id), panneau == nil, lampe == nil else { return }
            revenir()
        }
    }
}

enum Selecteur: Hashable {
    case photos, fichiers
}

/// Le chiffre que le client est en train d'écrire.
enum ChampChiffre: Hashable {
    case stock, caisse
}

/// Un fichier entier que le robot lit : les factures se cochent une par une.
struct LectureFichier: Hashable {
    var fichier: FichierLu
    var cochees = 0
    var finie: Bool { cochees >= fichier.lues }
}

extension Documents {
    static let aucun = Documents(rayons: [], documents: [])
}

extension Moment {
    /// L'heure qu'il est, à Paris.
    public static var maintenant: Moment {
        var calendrier = Calendar(identifier: .gregorian)
        calendrier.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        let c = calendrier.dateComponents([.year, .month, .day, .hour, .minute], from: .now)
        let jour = Jour(annee: c.year ?? 2027, mois: c.month ?? 1, jour: c.day ?? 1) ?? Jour(annee: 2027, mois: 1, jour: 1)!
        return Moment(jour: jour, heure: c.hour ?? 0, minute: c.minute ?? 0)
    }
}
