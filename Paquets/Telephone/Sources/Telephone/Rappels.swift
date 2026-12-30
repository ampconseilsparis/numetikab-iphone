import Foundation
import Noyau
import UserNotifications

/// Le prochain rappel, que l'iPhone garde lui-même. Il se repose à chaque ouverture, avec le bon nombre. Jamais un nom ni un montant.
public enum Rappels {
    private static let cle = "manque"

    /// `choisi` : il vient de le demander, l'iPhone peut lui poser la question. Sinon rien ne s'affiche, et le rappel arrive sans bruit.
    public static func poser(_ rappel: Rappel, _ manquants: Int, _ choisi: Bool) async {
        let centre = UNUserNotificationCenter.current()
        centre.removePendingNotificationRequests(withIdentifiers: [cle])
        guard let heure = quand(rappel) else { return }
        let permis = try? await centre.requestAuthorization(options: choisi ? [.alert, .sound] : [.alert, .sound, .provisional])
        guard permis == true, manquants > 0 else { return }

        centre.setNotificationCategories([UNNotificationCategory(identifier: cle, actions: [
            UNNotificationAction(identifier: "photo", title: Textes.Notification.photo, options: .foreground),
            UNNotificationAction(identifier: "plus-tard", title: Textes.Notification.plusTard),
        ], intentIdentifiers: [])])
        let contenu = UNMutableNotificationContent()
        contenu.title = Textes.Notification.manque(manquants)
        contenu.body = Textes.Notification.manqueSous
        contenu.categoryIdentifier = cle
        try? await centre.add(UNNotificationRequest(identifier: cle, content: contenu, trigger: UNCalendarNotificationTrigger(dateMatching: heure, repeats: false)))
    }

    private static func quand(_ r: Rappel) -> DateComponents? {
        switch r {
        case .lundi: DateComponents(hour: r.heure, minute: 0, weekday: 2)
        case .dimanche: DateComponents(hour: r.heure, minute: 0, weekday: 1)
        case .premier: DateComponents(day: 1, hour: r.heure, minute: 0)
        case .jamais: nil
        }
    }
}
