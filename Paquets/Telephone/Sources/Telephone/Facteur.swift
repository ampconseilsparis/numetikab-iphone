import BackgroundTasks
import Ecrans
import Liaison
import Noyau
import UIKit
import UserNotifications

/// Reçoit les messages du cabinet, et les porte à l'application.
public final class Facteur: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    private var adresse: AdresseIphone?
    private var touche: (avis: Avis, photo: Bool)?
    private var raccourci: Espace.Raccourci?
    /// Siri et l'icône parlent à celui-ci.
    public private(set) static weak var courant: Facteur?

    /// L'application, une fois prête. Ce qui est arrivé avant elle l'attendait ici.
    public weak var espace: Espace? {
        didSet {
            guard let espace else { return }
            if let adresse { espace.noterAdresse(adresse) }
            if let touche { espace.toucher(touche.avis, photo: touche.photo) }
            if let raccourci { espace.prendre(raccourci) }
            touche = nil
            raccourci = nil
        }
    }

    public func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Avant la fin de cette fonction : le message qui vient d'ouvrir l'application arrive juste après.
        UNUserNotificationCenter.current().delegate = self
        Self.courant = self
        for nom in [Relance.courte, Relance.longue] { BGTaskScheduler.shared.register(forTaskWithIdentifier: nom, using: nil, launchHandler: Self.reveiller) }
        Rappels.preparer()
        application.registerForRemoteNotifications()
        return true
    }

    // MARK: Sans être ouverte

    /// Ce que fait l'application quand l'iPhone la réveille sans l'ouvrir. Faux s'il reste quelque chose.
    public static var enFond: (@MainActor () async -> Bool)?

    private nonisolated static func reveiller(_ tache: BGTask) {
        nonisolated(unsafe) let tache = tache
        let travail = Task { @MainActor in
            let fini = await enFond?() ?? true
            if !fini { Relance.demander() }
            tache.setTaskCompleted(success: fini)
        }
        tache.expirationHandler = { travail.cancel() }
    }

    // MARK: Un raccourci

    public func prendre(_ r: Espace.Raccourci) {
        if let espace { espace.prendre(r) } else { raccourci = r }
    }

    /// Un appui long sur l'icône. L'application était fermée : le choix arrive ici. Elle était ouverte : il arrive à la fenêtre.
    public func application(_ application: UIApplication, configurationForConnecting seance: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let r = options.shortcutItem.flatMap({ Espace.Raccourci(rawValue: $0.type) }) { prendre(r) }
        let reglage = UISceneConfiguration(name: nil, sessionRole: seance.role)
        reglage.delegateClass = Fenetre.self
        return reglage
    }

    // MARK: L'adresse de cet iPhone

    public func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken jeton: Data) {
        let ecrit = jeton.map { String($0 >> 4, radix: 16) + String($0 & 15, radix: 16) }.joined()
        #if DEBUG
        let a = AdresseIphone(jeton: ecrit, essai: true)
        #else
        let a = AdresseIphone(jeton: ecrit, essai: false)
        #endif
        adresse = a
        espace?.noterAdresse(a)
    }

    /// Sans adresse, l'iPhone garde les rappels lui-même.
    public func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {}

    // MARK: Un message

    /// L'application est ouverte : le robot le dit, sans bandeau par-dessus.
    public nonisolated func userNotificationCenter(
        _ centre: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler fini: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let avis = Avis(n.request.content)
        nonisolated(unsafe) let fini = fini
        Task { @MainActor in
            let dit = if let avis, let espace { espace.recevoir(avis) } else { false }
            fini(dit ? [] : [.banner, .list, .sound])
        }
    }

    /// Il a touché le message, ou un de ses boutons. iOS attend la réponse sur le fil principal.
    public nonisolated func userNotificationCenter(
        _ centre: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler fini: @escaping () -> Void
    ) {
        let contenu = r.notification.request.content, avis = Avis(contenu), geste = r.actionIdentifier
        if geste == Rappels.plusTard { Rappels.redire(contenu) }
        nonisolated(unsafe) let fini = fini
        Task { @MainActor in
            if let avis, geste != Rappels.plusTard, geste != UNNotificationDismissActionIdentifier { porter(avis, photo: geste == Rappels.photo) }
            fini()
        }
    }

    private func porter(_ avis: Avis, photo: Bool) {
        if let espace { espace.toucher(avis, photo: photo) } else { touche = (avis, photo) }
    }
}

final class Fenetre: NSObject, UIWindowSceneDelegate {
    func windowScene(_ scene: UIWindowScene, performActionFor choix: UIApplicationShortcutItem, completionHandler fini: @escaping (Bool) -> Void) {
        let r = Espace.Raccourci(rawValue: choix.type)
        if let r { Facteur.courant?.prendre(r) }
        fini(r != nil)
    }
}
