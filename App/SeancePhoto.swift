#if DEBUG
import Ecrans
import Foundation
import SwiftUI

/// L'application reste ouverte et montre l'écran qu'on lui nomme : `outils/photographier.sh` les photographie tous, l'un après l'autre.
/// Le nom arrive dans `tmp/voulu`. Quand l'écran est posé, elle l'écrit dans `tmp/montre`.
struct SeancePhoto: View {
    @State private var espace: Espace?
    @State private var colis: Colis?
    @State private var numero = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let colis {
                // Comme l'iPhone la montre : une feuille, par-dessus l'autre application.
                RacinePartage(colis).id(numero)
                    .mask { UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34).ignoresSafeArea(edges: .bottom) }
            } else if let espace {
                Racine(espace).id(numero)
            }
        }
        .task { await suivre() }
    }

    private func suivre() async {
        let dossier = FileManager.default.temporaryDirectory
        var dernier = ""
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
            guard let nom = try? String(contentsOf: dossier.appending(path: "voulu"), encoding: .utf8), nom != dernier, let ecran = Vitrine(rawValue: nom) else { continue }
            dernier = nom
            let (e, appareil) = Exemple.espace(porte: ecran.porte, services: .demonstration, fige: true)
            numero += 1
            espace = e
            colis = nil
            // Un écran s'affiche, puis le client le touche : ici aussi.
            try? await Task.sleep(for: .milliseconds(250))
            await ecran.montrer(e, appareil)
            colis = ecran.colis(e)
            try? await Task.sleep(for: .milliseconds(300))
            try? nom.write(to: dossier.appending(path: "montre"), atomically: true, encoding: .utf8)
        }
    }
}
#endif
