import SafariServices
import UIKit

/// Une page du cabinet, ouverte dans l'application. Elle ne lit rien de ce que fait l'application, et l'application rien d'elle.
public enum PageWeb {
    /// Rend la main quand le client la ferme.
    public static func ouvrir(_ url: URL) async {
        guard url.scheme == "https", let ecran = Mail.devant() else { return }
        let retour = Fermeture()
        await withCheckedContinuation { suite in
            retour.suite = suite
            let page = SFSafariViewController(url: url)
            page.dismissButtonStyle = .done
            page.delegate = retour
            objc_setAssociatedObject(page, &Fermeture.cle, retour, .OBJC_ASSOCIATION_RETAIN)
            ecran.present(page, animated: true)
        }
    }
}

private final class Fermeture: NSObject, SFSafariViewControllerDelegate {
    nonisolated(unsafe) static var cle: UInt8 = 0
    var suite: CheckedContinuation<Void, Never>?

    func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
        suite?.resume()
        suite = nil
    }
}
