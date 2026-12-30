import Ecrans
import Foundation
import Network
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Ouverte par « Partager, puis NumetiKab » depuis n'importe quelle application.
final class Arrivee: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = RacinePartage.fond
        Polices.installer()
        let colis = Colis(reserve: .commune) { [weak self] in self?.extensionContext?.completeRequest(returningItems: nil) }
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
            await colis.partir(reseau: Self.reseau())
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
