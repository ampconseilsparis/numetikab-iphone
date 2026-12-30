import Foundation
import Noyau
import UserNotifications

/// Un seul rappel par semaine, que l'iPhone garde lui-même. Jamais un nom ni un montant.
public enum Rappels {
    private static let cle = "manque"

    public static func poser(_ rappel: Rappel, _ manquants: Int) async {
        let centre = UNUserNotificationCenter.current()
        centre.removePendingNotificationRequests(withIdentifiers: [cle])
        guard let heure = quand(rappel), manquants > 0 else { return }
        guard (try? await centre.requestAuthorization(options: [.alert, .sound])) == true else { return }

        centre.setNotificationCategories([UNNotificationCategory(identifier: cle, actions: [
            UNNotificationAction(identifier: "photo", title: Textes.Notification.photo, options: .foreground),
            UNNotificationAction(identifier: "plus-tard", title: Textes.Notification.plusTard),
        ], intentIdentifiers: [])])
        let contenu = UNMutableNotificationContent()
        contenu.title = Textes.Notification.manque(manquants)
        contenu.body = Textes.Notification.manqueSous
        contenu.categoryIdentifier = cle
        try? await centre.add(UNNotificationRequest(identifier: cle, content: contenu, trigger: UNCalendarNotificationTrigger(dateMatching: heure, repeats: true)))
    }

    /// Le matin, avant l'ouverture. Le premier du mois pour qui n'en veut qu'un.
    private static func quand(_ r: Rappel) -> DateComponents? {
        switch r {
        case .lundi: DateComponents(hour: 9, minute: 30, weekday: 2)
        case .dimanche: DateComponents(hour: 18, minute: 0, weekday: 1)
        case .premier: DateComponents(day: 1, hour: 9, minute: 30)
        case .jamais: nil
        }
    }
}
