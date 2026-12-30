import UIKit

/// La feuille de partage de l'iPhone : un mail, un message, l'imprimante. C'est le client qui choisit à qui il envoie.
public enum FeuilleDePartage {
    /// Rend la main quand c'est envoyé, ou qu'il a renoncé : les fichiers peuvent alors s'effacer.
    public static func ouvrir(_ fichiers: [URL]) async {
        guard !fichiers.isEmpty, let ecran = Mail.devant() else { return }
        await withCheckedContinuation { suite in
            let fin = Fin(suite), feuille = UIActivityViewController(activityItems: fichiers, applicationActivities: nil)
            // Une application refermée sans envoyer laisse la feuille ouverte : il peut encore en choisir une autre.
            feuille.completionWithItemsHandler = { activite, envoye, _, _ in
                if envoye || activite == nil { fin.dire() }
            }
            // Sur un grand écran, elle s'accroche à un endroit de la page.
            feuille.popoverPresentationController?.sourceView = ecran.view
            feuille.popoverPresentationController?.sourceRect = CGRect(x: ecran.view.bounds.midX, y: ecran.view.bounds.maxY, width: 0, height: 0)
            ecran.present(feuille, animated: true)
        }
    }
}

/// L'iPhone peut le dire deux fois, ou refermer la feuille sans le dire : la suite ne part qu'une fois, et toujours.
private final class Fin {
    private var suite: CheckedContinuation<Void, Never>?

    init(_ suite: CheckedContinuation<Void, Never>) { self.suite = suite }

    func dire() {
        suite?.resume()
        suite = nil
    }

    deinit { suite?.resume() }
}
