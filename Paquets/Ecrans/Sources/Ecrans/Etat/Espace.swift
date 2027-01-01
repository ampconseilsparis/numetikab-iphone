import Foundation
import Noyau
import Observation
import SwiftUI

/// Tout ce que l'application sait et montre en ce moment. Les écrans le lisent, les gestes le changent ici.
@Observable
public final class Espace {
    @ObservationIgnored private let _$observationRegistrar = Annonceur()

    enum Etat: Hashable {
        case ouvre, pret, panne
    }

    // MARK: Ce que dit le cabinet

    /// La liste du cabinet, avec ce qu'il a vraiment reçu. `mois` et `bilan` y ajoutent ce qui n'est pas encore parti.
    @ObservationIgnored var base = Manque()
    var etat = Etat.ouvre
    var accueil: Accueil?
    var societe: Societe?
    var mois: MoisEnCours?
    var bilan: BilanEnCours?
    /// Le cabinet n'a pas encore lu ses achats : rien ne dit que tout est arrivé.
    var enPreparation = false
    var papiers: [Papier] = []
    var documents = Documents.aucun
    /// L'équipe, ce qu'on lui demande, ce qu'il signe. Ses réponses y sont déjà, même pas encore parties.
    var gestion: Gestion?
    var messages: [Message] = []
    var idees: [String] = []
    /// Les réponses du cabinet qu'il n'a pas encore vues.
    var nonLus = 0
    var rappel = Rappel.lundi

    var embauche = BrouillonEmbauche()
    /// Le cadre où signer est ouvert, et ce qui y est dessiné.
    var signe = false
    var trace: [[CGPoint]] = []
    /// Les documents à signer déjà ouverts, et ce qu'il en a vu.
    var lettres: [ASigner.ID: Lettre] = [:]
    /// Les vrais fichiers déjà ouverts, gardés le temps de la séance.
    var originaux: [PieceRangee: Original] = [:]

    // MARK: Où on est

    public internal(set) var porte: Porte
    /// L'appareil photo, une carte, ou une pochette ouverte.
    var vue = Vue.photo
    var chemins: [Pochette: [Page]] = [:]
    /// Le paiement déplié dans la pochette Achats.
    var ligne: Paiement.ID?
    /// Achats montre toutes les factures, pas seulement celles qui manquent.
    var toutes = false
    var panneau: Panneau?
    var lampe: Lampe?
    var prise = Prise(but: .papier(nil))
    /// Le papier qui vient de partir : il peut encore revenir.
    var partance: Partance?
    /// Le même, le temps de voler jusqu'à sa pochette.
    var envol: Envol?
    /// Les cartes remises à plus tard. Elles repassent à la fin.
    var remis: [AFaire.ID] = []
    /// « Je l'ai » : les papiers qu'il a promis de montrer.
    var promis: [Paiement.ID] = []
    /// L'envers de la carte : ce qui lui manque, et pourquoi.
    var dos: Dos?
    /// L'application n'est plus à l'écran : l'appareil photo s'éteint.
    var dehors = false
    /// Une phrase du robot, le temps de la lire.
    var mot: Parole?
    /// Où regardent les yeux : vers le doigt.
    var regard = Regard.droit

    // MARK: Ce qui est en cours

    var reseau = true
    var file = FileEnvoi()
    /// Où étaient ceux qu'on a retrouvés.
    var retrouves: [Paiement.ID: String] = [:]
    var cherche = false
    var recherche = ""
    /// Le geste pour lequel l'avertissement est affiché.
    var force: Geste.ID?
    var stock: Montant?
    var caisse: Montant?
    /// Les chiffres repris de l'an dernier, que le client n'a pas écrits lui-même.
    var repris: Set<ChampChiffre> = []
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
    /// Chaque réussite se sent dans la main.
    var reussites = 0
    /// Chaque déclic aussi, et chaque photo floue.
    var declics = 0
    var ratees = 0
    var essaiPhoto = 0
    /// La liste de l'iPhone à ouvrir : ses photos, ou ses fichiers.
    var selecteur: Selecteur?

    /// La gestion telle que le cabinet l'a dite.
    @ObservationIgnored var baseGestion: Gestion?
    @ObservationIgnored let source: any Source
    @ObservationIgnored public let appareil: any Appareil
    @ObservationIgnored let services: Services
    /// L'adresse d'exemple ouvre la société d'exemple. Vrai si c'était elle : le cabinet n'en sait rien.
    @ObservationIgnored public var versExemple: @MainActor (String) -> Bool = { _ in false }
    /// Ce qui attend le réseau, gardé même si l'application se ferme.
    @ObservationIgnored let reserve: Reserve?
    @ObservationIgnored let horloge: () -> Moment
    /// Pour photographier un écran : rien ne bouge, rien ne s'efface.
    @ObservationIgnored let fige: Bool
    /// Combien de secondes un papier reste rattrapable avant de partir. Zéro dans les essais.
    @ObservationIgnored var delai = 4.0
    @ObservationIgnored var taches: [Tache: Task<Void, Never>] = [:]
    /// Le papier dont on parle : le client doit montrer son paiement, ou dire ce qu'il en fait.
    var enMain: Cliche?
    /// Les photos de la pile qui se lisent encore.
    @ObservationIgnored var lectures: [UUID: Task<[Cliche], Never>] = [:]
    /// Les dernières pages parties : le même papier, resté sur la table, ne part pas deux fois.
    @ObservationIgnored var parties: [PageLue] = []
    /// L'appareil photo est allumé, ou il s'allume.
    @ObservationIgnored var allume = false
    /// Un papier de la pile est en train de se ranger.
    @ObservationIgnored var trie = false
    /// La photo se prend en ce moment : l'appareil ne s'éteint pas au milieu.
    @ObservationIgnored var capte = false
    /// Les originaux qui attendent de partir.
    @ObservationIgnored var attente: [Envoi.ID: Depot] = [:]
    /// Ses réponses qui attendent de partir, dans l'ordre où il les a données.
    @ObservationIgnored var carnet: [Reponse] = []
    /// Les gestes rouverts pour changer une réponse. S'il repart sans valider, l'ancienne revient.
    @ObservationIgnored var rouverts: Set<Geste.ID> = []
    @ObservationIgnored var rattrape = false
    @ObservationIgnored var repond = false
    /// Le rappel posé sur l'iPhone : on n'y revient que si quelque chose change.
    @ObservationIgnored var rappelPose: Programme?
    /// L'iPhone laisse-t-il passer les messages ? Vide tant qu'il ne l'a pas demandé.
    var permis: Bool?
    /// Le message qu'il vient de toucher : sa page s'ouvre dès que c'est possible.
    @ObservationIgnored var touche: (avis: Avis, photo: Bool)?
    /// Ce qu'il a demandé depuis l'icône, Siri ou le bouton Action.
    @ObservationIgnored var raccourci: Raccourci?
    /// Où vivent les fichiers le temps d'un partage.
    @ObservationIgnored let dossierPartage = URL.temporaryDirectory.appending(path: "partage-" + UUID().uuidString)
    /// L'adresse que le cabinet connaît déjà.
    @ObservationIgnored var adresse: AdresseIphone?
    @ObservationIgnored var adresseDonnee: AdresseIphone?
    /// L'heure où il a quitté l'application. Vide tant qu'il est dedans.
    @ObservationIgnored var sortie: Date?

    enum Tache: Hashable { case mot, regard, viseur, declic, suivi(Papier.ID), partance, retour, reprise, rappel }

    public init(
        source: any Source, appareil: any Appareil, services: Services, reserve: Reserve? = nil, porte: Porte = .mail, revient: Bool = false,
        fige: Bool = false, horloge: @escaping () -> Moment = { .maintenant }
    ) {
        self.source = source
        self.appareil = appareil
        self.services = services
        self.reserve = reserve
        self.porte = porte
        self.revient = revient
        self.fige = fige
        self.horloge = horloge
    }

    // MARK: Charger

    /// Le cabinet sait qui est là, même si l'iPhone redemande un visage.
    var connu: Bool { porte == .ouverte || porte == .confirmer }

    /// Tant que l'application est là : charger si la personne est connue, puis écouter le cabinet.
    func vivre() async {
        guard !fige else { return }
        relireReserve()
        if connu {
            Task { await rattraper() }
            if etat != .pret { await charger() }
        }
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
        guard !fige, connu else { return }
        // « Partager » a pu y laisser un papier, et les réglages de l'iPhone changer.
        relireReserve()
        await lirePermis()
        file.reprendre()
        // Ses réponses d'abord : la liste qui revient en tient compte.
        await repondreEnAttente()
        await charger()
        await rattraper()
    }

    public func changerReseau(_ present: Bool) {
        guard present != reseau else { return }
        withAnimation(mouvement(.glisse)) { reseau = present }
        guard present else { return }
        file.reprendre()
        Task {
            if etat == .panne { await charger() }
            await rattraper()
        }
    }

    /// À l'ouverture, puis à chaque retour dans l'application.
    public func charger() async {
        let demandee = societe?.id, premiere = etat != .pret
        do {
            let source = source
            async let a = source.accueil(), m = source.manque(), p = source.papiers()
            async let d = Self.auMieux { try await source.documents() }, c = Self.auMieux { try await source.conversation() }, g = Self.auMieux { try await source.gestion() }
            let (accueil, manque, papiers) = try await (a, m, p)
            let (documents, conversation, gestion) = try await (d, c, g)
            // Une autre société a été choisie entre-temps : cette réponse ne la regarde pas.
            guard societe?.id == demandee, demandee == nil || ici(manque.societe) else { return }
            withAnimation(mouvement(.glisse)) {
                self.accueil = accueil
                societe = accueil.societes.first { $0.id == demandee } ?? accueil.societes.first
            }
            rappel = rappelDit ?? accueil.rappel
            base = manque
            self.papiers = papiers
            if let documents { self.documents = documents }
            if let gestion { baseGestion = gestion }
            if let conversation { poser(conversation) }
            etat = .pret
            // « Partager » saura chez qui va un papier.
            if let societe { reserve?.retenir(Reserve.Ici(societe: societe.id, nom: societe.nom, cabinet: accueil.cabinet.nom)) }
            recalculer()
            donnerAdresse()
            if premiere { reprendrePile() }
            suivreAvis()
        } catch is AccesFerme {
            refermer()
        } catch {
            if societe?.id == demandee, etat != .pret { etat = .panne }
        }
    }

    /// Une rubrique qui ne se lit pas garde ce qu'elle montrait : elle n'empêche jamais d'envoyer un papier. Un accès fermé, lui, ferme tout.
    private static func auMieux<T: Sendable>(_ lire: @Sendable () async throws -> T) async throws -> T? {
        do {
            return try await lire()
        } catch let ferme as AccesFerme {
            throw ferme
        } catch {
            return nil
        }
    }

    /// Écoute le cabinet tant que l'application est ouverte.
    public func ecouter() async {
        for await n in await source.nouvelles() {
            switch n {
            case .manque(let manque) where ici(manque.societe):
                let avant = bilan
                base = manque
                withAnimation(mouvement(.route)) { recalculer() }
                annoncer(depuis: avant)
            case .papiers(let liste, let s) where ici(s): recevoir(liste)
            case .conversation(let c, let s) where ici(s): recevoir(c)
            case .fermee: refermer()
            // Il regarde une autre société.
            default: break
            }
        }
    }

    // MARK: Ce que les écrans demandent souvent

    var aujourdhui: Jour { horloge().jour }
    var prenom: String { accueil?.personne.prenom ?? "" }
    var collaborateur: String { accueil?.cabinet.collaborateur ?? "" }
    var cabinet: String { accueil?.cabinet.nom ?? "" }
    /// Certaines personnes envoient les factures sans voir les documents.
    var voitTout: Bool { societe?.droits != .factures }
    /// Ses papiers sont dessinés : ils n'ont pas de vrai fichier.
    var exemple: Bool { societe?.id == Societe.exemple }
    /// La société a son adresse : ce qu'on y répond arrive au cabinet sans lui.
    var arriveSeul: Bool { societe?.adressePapiers.isEmpty == false }

    var pochette: Pochette? { if case .pochette(let p) = vue { p } else { nil } }
    var chemin: [Page] { pochette.flatMap { chemins[$0] } ?? [] }
    var page: Page? { chemin.last }

    /// Tout ce dont on a la liste : le mois demandé, puis le reste de l'année.
    var dus: [Fournisseur] { (mois?.fournisseurs ?? []) + (bilan?.fournisseurs ?? []) }
    /// Une ligne du mois, comme les cartes la montrent.
    func fournisseur(_ id: Fournisseur.ID) -> Fournisseur? { mois.flatMap { Regroupement.ranger($0.fournisseurs).first { $0.id == id } } }
    func fournisseur(de paiement: Paiement.ID) -> (Fournisseur, Paiement)? {
        for f in dus {
            if let p = f.paiements.first(where: { $0.id == paiement }) { return (f, p) }
        }
        return nil
    }
    func geste(_ id: Geste.ID) -> Geste? { bilan?.gestes.first { $0.id == id } }
    func papier(_ id: Papier.ID) -> Papier? { papiers.first { $0.id == id } }

    // MARK: Aller et venir

    /// Change d'écran. L'appareil photo s'allume et s'éteint tout seul.
    func aller(_ v: Vue) {
        taches[.retour]?.cancel()
        withAnimation(mouvement(.glisse)) {
            if v != vue {
                force = nil
                champ = nil
                ligne = nil
                toutes = false
                dos = nil
                refermerGestes()
            }
            vue = v
            panneau = nil
            // Il n'a finalement rien montré : l'appareil prend de nouveau tout ce qui vient.
            if prise.but != .papier(nil) || prise.chez != nil, prise.repose { prise = Prise(but: .papier(nil)) }
        }
        mot = nil
        veiller()
    }

    /// Il y va pour un instant : rien ne se referme derrière lui.
    func passer(a v: Vue) {
        withAnimation(mouvement(.glisse)) {
            vue = v
            panneau = nil
        }
        mot = nil
        veiller()
    }

    /// Toucher une pochette l'ouvre. La toucher encore la referme, sur l'appareil photo.
    func toucher(_ p: Pochette) {
        guard pochette == p else { return aller(.pochette(p)) }
        if chemin.isEmpty { aller(.photo) } else { fermerPages() }
    }

    /// Ouvre une page, dans la pochette où il est, ou dans celle qui la contient.
    func ouvrir(_ p: Page, dans ou: Pochette? = nil) {
        if let ou, pochette != ou {
            chemins[ou] = []
            aller(.pochette(ou))
        }
        guard let pochette else { return }
        withAnimation(mouvement(.glisse)) { chemins[pochette, default: []].append(p) }
        mot = nil
    }

    func revenir() {
        guard let pochette else { return }
        withAnimation(mouvement(.glisse)) {
            _ = chemins[pochette]?.popLast()
            force = nil
            champ = nil
            refermerGestes()
        }
        mot = nil
    }

    private func fermerPages() {
        while !chemin.isEmpty { revenir() }
    }

    /// Un geste rouvert et laissé tel quel : sa réponse d'avant revient.
    private func refermerGestes() {
        guard !rouverts.isEmpty else { return }
        rouverts = []
        recalculer()
    }

    func montrer(_ p: Panneau?) {
        withAnimation(mouvement(.glisse)) { panneau = p }
        motif = nil
        cherche = false
        mot = nil
        veiller()
    }

    func eclairer(_ l: Lampe) {
        withAnimation(mouvement(.glisse)) {
            lampe = l
            panneau = nil
        }
        mot = nil
        veiller()
    }

    /// Referme ce qu'il lisait.
    func eteindre() {
        withAnimation(mouvement(.glisse)) { lampe = nil }
        mot = nil
        lecture = nil
        signe = false
        trace = []
        veiller()
    }

    /// Une autre société de la même personne : tout se recharge.
    func changerSociete(_ s: Societe) {
        guard s.id != societe?.id else { return }
        // Une photo qui se lit encore part chez celle qu'il quitte. Une page qui attend sa suite, elle, l'y attend.
        if prise.pile.contains(where: { $0.cliches.isEmpty }) { laisser() }
        withAnimation(mouvement(.glisse)) {
            vider()
            societe = s
        }
        veiller()
        Task {
            await source.choisir(s.id)
            guard societe?.id == s.id else { return }
            await charger()
        }
    }

    /// Plus rien de la société à l'écran. Ce qui attend de partir reste : chaque papier sait à qui il est.
    func vider() {
        appareil.fermer()
        allume = false
        parties = []
        for (nom, t) in taches where nom != .reprise && nom != .rappel { t.cancel() }
        taches = taches.filter { $0.key == .reprise || $0.key == .rappel }
        etat = .ouvre
        base = Manque()
        rouverts = []
        mois = nil
        bilan = nil
        enPreparation = false
        papiers = []
        documents = .aucun
        baseGestion = nil
        gestion = nil
        embauche = BrouillonEmbauche()
        signe = false
        trace = []
        lettres = [:]
        oublierOriginaux()
        messages = []
        idees = []
        nonLus = 0
        vue = .photo
        chemins = [:]
        ligne = nil
        toutes = false
        panneau = nil
        lampe = nil
        partance = nil
        envol = nil
        remis = []
        promis = []
        dos = nil
        mot = nil
        motif = nil
        retrouves = [:]
        cherche = false
        recherche = ""
        force = nil
        stock = nil
        caisse = nil
        repris = []
        champ = nil
        lecture = nil
        question = ""
        attendReponse = false
        enMain = nil
        prise = Prise(but: .papier(nil))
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
}

enum Selecteur: Hashable {
    case photos, fichiers
}

/// Ce qui est écrit sur une page déjà partie : de quoi la reconnaître, sans garder sa photo.
struct PageLue: Hashable {
    var lecture: Lecture
    var lignes: [String]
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
