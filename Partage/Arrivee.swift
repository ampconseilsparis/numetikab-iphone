import Ecrans
import Foundation
import Liaison
import Network
import Noyau
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Ouverte par « Partager, puis NumetiKab » depuis n'importe quelle application.
final class Arrivee: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = RacinePartage.fond
        Polices.installer()
        Reserve.reunir()
        let voie = Self.voie()
        let colis = Colis(reserve: .commune, voie: voie) { [weak self] in self?.extensionContext?.completeRequest(returningItems: nil) }
        let vue = UIHostingController(rootView: RacinePartage(colis))
        addChild(vue)
        vue.view.backgroundColor = RacinePartage.fond
        vue.view.frame = view.bounds
        vue.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(vue.view)
        vue.didMove(toParent: self)
        // Le temps de tout garder, un doigt qui glisse ne la ferme pas.
        isModalInPresentation = true
        Task {
            await colis.recevoir(documents())
            isModalInPresentation = false
            // Ce qui ne partira pas d'ici partira plus tard, sans que personne rouvre l'application.
            Relance.demander()
            await colis.partir(reseau: Self.reseau())
        }
    }

    /// Le vrai cabinet reçoit d'ici, tout de suite. Le cabinet de la société d'exemple, lui, est dans l'application.
    private static func voie() -> Colis.Voie {
        let cles = ClesDeLaPuce(ensemble: Ensemble.nom)
        // Sans dossier commun, le trousseau dit chez qui. S'il ne le dit pas non plus, rien ne peut partir d'ici.
        if Ensemble.nom == nil {
            guard let chez = cles.chez else { return .seule }
            Reserve.commune.retenir(chez)
        }
        if Reserve.commune.ici?.societe == Societe.exemple { return .exemple }
        guard (try? cles.appareil) != nil else { return .application }
        let source = Cabinet.source(cles)
        if Ensemble.nom == nil { rattraper(source) }
        return .cabinet(Colis.Porteur(porter: { envoi, depot in _ = try await source.deposer(envoi, depot) }, finir: finir))
    }

    /// L'application ne voit pas ce que cette fenêtre a gardé la dernière fois : c'est donc elle qui le renvoie.
    private static func rattraper(_ source: SourceCabinet) {
        let restes = Reserve.commune.papiers()
        guard !restes.isEmpty else { return }
        finir {
            for g in restes where (try? await source.deposer(g.envoi.id, g.depot)) != nil { Reserve.commune.oublier(g.envoi.id) }
        }
    }

    /// L'iPhone laisse à cette fenêtre le temps de finir, même refermée. S'il en a besoin avant, il reprend la main.
    private static func finir(_ travail: @escaping @MainActor () async -> Void) {
        let fini = DispatchSemaphore(value: 0)
        Task {
            await travail()
            fini.signal()
        }
        ProcessInfo.processInfo.performExpiringActivity(withReason: "envoi") { rendre in
            if rendre { fini.signal() } else { fini.wait() }
        }
    }

    /// Les fichiers partagés, dans l'ordre où ils ont été choisis. Ils se lisent un par un.
    private func documents() -> [@MainActor () async -> Colis.Document?] {
        let pieces = (extensionContext?.inputItems ?? []).compactMap { ($0 as? NSExtensionItem)?.attachments }.flatMap { $0 }
        var suite: [@MainActor () async -> Colis.Document?] = []
        for p in pieces {
            guard let genre = p.genre else { continue }
            suite.append { await p.document(genre) }
        }
        return suite
    }

    private static func reseau() async -> Bool {
        for await chemin in NWPathMonitor() { return chemin.status == .satisfied }
        return true
    }
}

private extension NSItemProvider {
    /// Le fichier lui-même : un PDF d'abord, puis une image. Une page web, ou un bout de texte sélectionné, n'en est pas un.
    var genre: UTType? {
        let genres = registeredContentTypes.filter { $0.conforms(to: .data) && !$0.conforms(to: .url) && (suggestedName != nil || !$0.conforms(to: .text)) }
        let choisi = genres.first { $0.conforms(to: .pdf) } ?? genres.first { $0.conforms(to: .image) } ?? genres.first
        return choisi ?? (registeredContentTypes.contains(.fileURL) ? .fileURL : nil)
    }

    /// Vide si l'autre application ne le donne pas.
    func document(_ genre: UTType) async -> Colis.Document? {
        guard genre != .fileURL else { return await parAdresse() }
        return await withCheckedContinuation { suite in
            // Ce fichier disparaît dès que cette fonction rend la main.
            _ = loadFileRepresentation(forTypeIdentifier: genre.identifier) { adresse, _ in
                suite.resume(returning: adresse.flatMap { Colis.Document(adresse: $0, genre: genre) })
            }
        }
    }

    /// Certaines applications disent seulement où il est.
    private func parAdresse() async -> Colis.Document? {
        await withCheckedContinuation { suite in
            _ = loadObject(ofClass: URL.self) { adresse, _ in
                guard let adresse else { return suite.resume(returning: nil) }
                let permis = adresse.startAccessingSecurityScopedResource()
                defer { if permis { adresse.stopAccessingSecurityScopedResource() } }
                suite.resume(returning: Colis.Document(adresse: adresse, genre: UTType(filenameExtension: adresse.pathExtension)))
            }
        }
    }
}

private nonisolated extension Colis.Document {
    /// Lu sans être chargé en mémoire : une fenêtre de partage en a très peu.
    init?(adresse: URL, genre: UTType?) {
        guard let fichier = try? Data(contentsOf: adresse, options: .alwaysMapped) else { return nil }
        self.init(fichier, nom: adresse.lastPathComponent, genre: genre)
    }
}
