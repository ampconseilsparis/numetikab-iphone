import Foundation
import Noyau
import Observation
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// Ce qui arrive par « Partager, puis NumetiKab ». Rien à choisir : chaque document est gardé tout de suite, puis il part.
/// Ce que c'est, le cabinet le trouve tout seul en le recevant.
@Observable
public final class Colis {
    @ObservationIgnored private let _$observationRegistrar = Annonceur()

    /// Un fichier, tel que l'autre application le donne.
    public nonisolated struct Document: Sendable {
        public var fichier: Data
        public var nom: String?
        public var genre: UTType?

        public init(_ fichier: Data, nom: String? = nil, genre: UTType? = nil) {
            self.fichier = fichier
            self.nom = nom
            self.genre = genre
        }
    }

    enum Etat: Hashable {
        case arrive, parti
        /// Pas de réseau : il partira tout seul.
        case garde
        /// Quelque chose à lire : la fenêtre attend qu'il la ferme.
        case explique
    }

    /// Une page posée sous la lampe.
    struct Page: Identifiable {
        let id: Int
        let nom: String
        var image: UIImage?
    }

    /// Un fichier qui ne passe pas. Sans raison : l'autre application ne l'a pas donné.
    struct Laisse: Hashable {
        let nom: String
        let raison: Envoi.Refus?
    }

    private(set) var etat = Etat.arrive
    private(set) var pages: [Page] = []
    /// Combien l'autre application en donne.
    private(set) var combien = 1
    /// Combien sont gardés, prêts à partir.
    private(set) var pris = 0
    private(set) var laisses: [Laisse] = []
    /// Les pages sont sur le petit robot.
    private(set) var charge = false
    private(set) var reussites = 0

    /// Chez qui ils vont. Vide tant que personne n'est entré dans NumetiKab sur cet iPhone.
    let ici: Reserve.Ici?
    /// Pour photographier un écran : rien ne bouge, rien ne se ferme.
    let fige: Bool
    private let reserve: Reserve
    @ObservationIgnored private let fermer: @MainActor () -> Void
    @ObservationIgnored private var gardes: [Envoi.ID] = []
    /// Tout est gardé : la fenêtre peut se fermer.
    @ObservationIgnored private var tout = false
    @ObservationIgnored private var presse = false
    @ObservationIgnored private var annule = false
    @ObservationIgnored private var ferme = false

    public init(reserve: Reserve, fige: Bool = false, fermer: @escaping @MainActor () -> Void) {
        self.reserve = reserve
        self.fige = fige
        self.fermer = fermer
        ici = reserve.ici
    }

    var parole: Parole {
        switch etat {
        case .arrive: Paroles.jePrends(combien)
        case .parti: Paroles.cestParti
        case .garde: Paroles.garde(pris, reseau: false)
        case .explique: laisses.isEmpty ? Paroles.sansAcces(pris) : Paroles.sauf(laisses.count, pris: pris)
        }
    }

    /// Pourquoi quelque chose n'est pas parti, et quoi faire.
    var pourquoi: (titre: String, suite: String)? {
        guard let premier = laisses.first else { return nil }
        if laisses.count > 1 { return (Textes.Partage.restes(laisses.count), Textes.Partage.unParUn) }
        return (premier.raison.map(Textes.Envoi.refus) ?? Textes.Partage.pasArrive, Textes.Envoi.refusSuite(premier.raison ?? .vide))
    }

    // MARK: Les prendre

    /// Tout est gardé sur l'iPhone avant le reste : la fenêtre peut se fermer, rien ne se perd.
    /// Un fichier à la fois : l'iPhone donne très peu de mémoire à une fenêtre de partage.
    public func recevoir(_ documents: [@MainActor () async -> Document?]) async {
        combien = max(1, documents.count)
        if documents.isEmpty { laisser(Textes.Partage.nom(nil), nil) }
        for document in documents where !annule { await prendre(document()) }
        tout = true
    }

    private func prendre(_ d: Document?) async {
        // Il a annulé pendant qu'elle le lisait.
        guard !annule else { return }
        guard let d else { return laisser(Textes.Partage.nom(nil), nil) }
        let nom = Textes.Partage.nom(d.nom)
        let depot = Depot(fichier: d.fichier, genre: .aTrier, lecture: Lecture(nature: .document), origine: .partage, societe: ici?.societe, nom: d.nom)
        let envoi = Envoi(empreinte: depot.empreinte, nom: nom, octets: d.fichier.count)
        var file = FileEnvoi()
        if case .refuse(let raison) = file.ajouter(envoi) { return laisser(nom, raison) }
        do {
            try reserve.garder(envoi, depot)
        } catch {
            return laisser(nom, nil)
        }
        gardes.append(envoi.id)
        pris += 1
        guard pages.count < 3 else { return }
        var image: UIImage?
        if !fige { image = await apercu(envoi.id, d.genre) }
        withAnimation(mouvement(.glisse)) { pages.append(Page(id: pages.count, nom: nom, image: image)) }
    }

    private func laisser(_ nom: String, _ raison: Envoi.Refus?) { laisses.append(Laisse(nom: nom, raison: raison)) }

    /// La première page, dessinée par l'iPhone. Une seconde au plus : un fichier qu'il ne sait pas montrer n'arrête rien.
    private func apercu(_ id: Envoi.ID, _ genre: UTType?) async -> UIImage? {
        // Une photo se réduit tout de suite, sans rien demander à l'iPhone.
        if let photo = await Vignette.lire(reserve.original(id)) { return photo }
        let demande = QLThumbnailGenerator.Request(fileAt: reserve.original(id), size: FeuilletVue.grand, scale: 2, representationTypes: .thumbnail)
        demande.contentType = genre
        let (images, sortie) = AsyncStream.makeStream(of: UIImage?.self)
        dessiner(demande, sortie)
        Task {
            try? await Task.sleep(for: .seconds(1))
            sortie.yield(nil)
        }
        for await image in images { return image }
        return nil
    }

    private func dessiner(_ demande: QLThumbnailGenerator.Request, _ sortie: AsyncStream<UIImage?>.Continuation) {
        QLThumbnailGenerator.shared.generateBestRepresentation(for: demande) { @Sendable page, _ in sortie.yield(page?.uiImage) }
    }

    // MARK: Les emporter

    /// Les pages montent sur le petit robot, qui les emporte. Puis la fenêtre se referme toute seule.
    public func partir(reseau: Bool) async {
        guard !annule else { return }
        if ici == nil || !laisses.isEmpty { return expliquer() }
        if presse { return quitter() }
        await patienter(0.45)
        withAnimation(mouvement(.glisse)) { charge = true }
        await patienter(0.42)
        guard reseau else {
            withAnimation(mouvement(.glisse)) { etat = .garde }
            await patienter(2.6)
            return quitter()
        }
        withAnimation(mouvement(.route)) { etat = .parti }
        await patienter(1.15)
        reussites += 1
        // Le temps de lire la phrase, ou de l'entendre.
        await patienter(UIAccessibility.isVoiceOverRunning ? 4 : 1)
        quitter()
    }

    /// Sous la lampe, il ne reste que ce qui n'est pas passé.
    private func expliquer() {
        withAnimation(mouvement(.glisse)) {
            if !laisses.isEmpty { pages = laisses.prefix(3).enumerated().map { Page(id: $0.offset, nom: $0.element.nom) } }
            etat = .explique
        }
    }

    // MARK: Ce que le client touche

    /// Il touche la fenêtre : elle se ferme dès que tout est gardé.
    func toucher() {
        if tout { quitter() } else { presse = true }
    }

    var annulable: Bool { etat != .explique || pris > 0 }

    /// Ce n'était pas pour le cabinet : rien ne part.
    func annuler() {
        annule = true
        gardes.forEach(reserve.oublier)
        quitter()
    }

    private func quitter() {
        guard !ferme else { return }
        ferme = true
        fermer()
    }

    private func mouvement(_ a: Animation) -> Animation? { fige ? nil : a }

    private func patienter(_ secondes: Double) async {
        guard !fige else { return }
        try? await Task.sleep(for: .seconds(secondes))
    }
}

#if DEBUG
extension Colis {
    /// Pour une photo : la fenêtre, arrêtée sur un instant.
    convenience init(_ etat: Etat, chez societe: Societe?, pages: [Page], pris: Int = 1, laisses: [Laisse] = []) {
        let reserve = Reserve(dossier: .temporaryDirectory.appending(path: "vitrine"))
        reserve.vider()
        if let societe { reserve.retenir(Reserve.Ici(societe: societe.id, nom: societe.nom)) }
        self.init(reserve: reserve, fige: true) {}
        self.etat = etat
        self.pages = pages
        self.pris = pris
        self.laisses = laisses
        combien = max(1, pages.count)
        charge = etat == .parti
    }
}
#endif
