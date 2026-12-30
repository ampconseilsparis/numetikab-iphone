import Ecrans
import MessageUI
import UIKit

/// Ouvre le mail déjà écrit, dans la boîte du client. C'est lui qui l'envoie.
public enum Mail {
    /// Vrai s'il est parti.
    public static func ecrire(_ c: Courriel) async -> Bool {
        guard MFMailComposeViewController.canSendMail(), let ecran = devant() else { return await autreApplication(c) }
        let retour = Retour()
        return await withCheckedContinuation { suite in
            retour.suite = suite
            let feuille = MFMailComposeViewController()
            feuille.mailComposeDelegate = retour
            if c.a.contains("@") { feuille.setToRecipients([c.a]) }
            feuille.setSubject(c.objet)
            feuille.setMessageBody(c.corps, isHTML: false)
            // La feuille garde son retour tant qu'elle est ouverte.
            objc_setAssociatedObject(feuille, &Retour.cle, retour, .OBJC_ASSOCIATION_RETAIN)
            ecran.present(feuille, animated: true)
        }
    }

    /// Le client n'utilise pas Mail : on ouvre l'application qu'il a choisie.
    private static func autreApplication(_ c: Courriel) async -> Bool {
        var lien = URLComponents()
        lien.scheme = "mailto"
        lien.path = c.a.contains("@") ? c.a : ""
        lien.queryItems = [URLQueryItem(name: "subject", value: c.objet), URLQueryItem(name: "body", value: c.corps)]
        guard let url = lien.url else { return false }
        return await UIApplication.shared.open(url)
    }

    private static func devant() -> UIViewController? {
        let fenetre = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        var ecran = fenetre?.rootViewController
        while let dessus = ecran?.presentedViewController { ecran = dessus }
        return ecran
    }
}

/// Envoyé, ou refermé sans l'envoyer.
private final class Retour: NSObject, MFMailComposeViewControllerDelegate {
    nonisolated(unsafe) static var cle: UInt8 = 0
    var suite: CheckedContinuation<Bool, Never>?

    func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: (any Error)?) {
        controller.dismiss(animated: true)
        suite?.resume(returning: result == .sent)
        suite = nil
    }
}
