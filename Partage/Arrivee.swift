import Ecrans
import SwiftUI
import Telephone
import UniformTypeIdentifiers

/// Ouverte par « Partager, puis NumetiKab » depuis n'importe quelle application.
final class Arrivee: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        Polices.installer()
        let espace = Exemple.espace(appareil: AppareilPhoto(), porte: .ouverte, services: .demonstration)
        let vue = UIHostingController(rootView: RacinePartage(espace))
        addChild(vue)
        vue.view.frame = view.bounds
        vue.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(vue.view)
        vue.didMove(toParent: self)
        Task { [weak self] in
            guard let arrives = await self?.documents() else { return }
            await espace.partager(arrives) { self?.extensionContext?.completeRequest(returningItems: nil) }
        }
    }

    /// Les fichiers partagés, dans l'ordre où ils ont été choisis.
    private func documents() async -> [Data] {
        let pieces = (extensionContext?.inputItems ?? []).compactMap { ($0 as? NSExtensionItem)?.attachments }.flatMap { $0 }
        var lus: [Data] = []
        for p in pieces {
            // Une adresse de fichier n'est pas le fichier.
            let genres = p.registeredTypeIdentifiers.compactMap { UTType($0) }.filter { $0.conforms(to: .data) && !$0.conforms(to: .url) }
            guard let genre = genres.first?.identifier else { continue }
            if let d = await p.donnees(genre) { lus.append(d) }
        }
        return lus
    }
}

private extension NSItemProvider {
    func donnees(_ genre: String) async -> Data? {
        await withCheckedContinuation { suite in
            _ = loadDataRepresentation(forTypeIdentifier: genre) { d, _ in suite.resume(returning: d) }
        }
    }
}
