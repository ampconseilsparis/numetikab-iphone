import Foundation
import Noyau
import UserNotifications

/// Les messages de l'iPhone : ceux qu'il garde lui-même, la permission de les montrer, et la pastille sur l'icône.
public nonisolated enum Rappels {
    static let photo = "photo", plusTard = "plus-tard"

    /// `choisi` : il vient de le demander, l'iPhone peut lui poser la question. Sinon rien ne s'affiche, et le rappel arrive sans bruit.
    public static func poser(_ p: Programme, _ choisi: Bool) async {
        let centre = UNUserNotificationCenter.current(), maintenant = Moment.maintenant
        let promis = await centre.pendingNotificationRequests().first { $0.identifier == plusTard }.flatMap { moment($0.trigger) }
        centre.removeAllPendingNotificationRequests()
        await ranger()
        try? await centre.setBadgeCount(p.pastille)
        guard p.rappel != .jamais else { return }
        let options: UNAuthorizationOptions = choisi ? [.alert, .sound, .badge] : [.alert, .sound, .badge, .provisional]
        guard (try? await centre.requestAuthorization(options: options)) == true else { return }
        try? await centre.setBadgeCount(p.pastille)
        var suite = p.prevus(apres: maintenant).map { (nom: $0.avis.sorte.rawValue, prevu: $0) }
        if let redit = p.redit(promis, apres: maintenant) { suite.append((nom: plusTard, prevu: redit)) }
        for (nom, prevu) in suite {
            let contenu = UNMutableNotificationContent()
            contenu.title = prevu.titre
            contenu.body = prevu.texte
            contenu.sound = .default
            contenu.categoryIdentifier = prevu.avis.sorte.rawValue
            contenu.userInfo = ["avis": prevu.avis.mots]
            try? await centre.add(UNNotificationRequest(identifier: nom, content: contenu, trigger: minuterie(prevu.quand)))
        }
    }

    public static func permis() async -> Bool? {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .denied: false
        case .notDetermined, .provisional: nil
        default: true
        }
    }

    /// Ce que le client peut faire d'un message sans ouvrir l'application.
    static func preparer() {
        let prendre = UNNotificationAction(identifier: photo, title: Textes.Notification.photo, options: .foreground)
        let demain = UNNotificationAction(identifier: plusTard, title: Textes.Notification.plusTard)
        let boutons: [Avis.Sorte: [UNNotificationAction]] = [.manque: [prendre, demain], .mois: [demain], .reprendre: [prendre]]
        let genres = boutons.map { UNNotificationCategory(identifier: $0.key.rawValue, actions: $0.value, intentIdentifiers: []) }
        UNUserNotificationCenter.current().setNotificationCategories(Set(genres))
    }

    /// « Me le redire demain » : le même message, dans l'après-midi.
    static func redire(_ contenu: UNNotificationContent) {
        let demain = Moment(jour: Moment.maintenant.jour.lendemain, heure: 15, minute: 0)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: plusTard, content: contenu, trigger: minuterie(demain)))
    }

    /// Il est dans l'application : un rappel encore affiché par l'iPhone ne dit plus rien d'utile. « Votre TVA part demain » reste jusqu'au soir.
    private static func ranger() async {
        let centre = UNUserNotificationCenter.current(), rappels: Set = [Avis.Sorte.manque.rawValue, Avis.Sorte.mois.rawValue]
        let vus = await centre.deliveredNotifications().filter { n in
            let genre = n.request.content.categoryIdentifier
            return rappels.contains(genre) || (genre == Avis.Sorte.tva.rawValue && !Calendar.current.isDateInToday(n.date))
        }
        centre.removeDeliveredNotifications(withIdentifiers: vus.map(\.request.identifier))
    }

    private static func minuterie(_ m: Moment) -> UNCalendarNotificationTrigger {
        let quand = DateComponents(year: m.jour.annee, month: m.jour.mois, day: m.jour.jour, hour: m.heure, minute: m.minute)
        return UNCalendarNotificationTrigger(dateMatching: quand, repeats: false)
    }

    private static func moment(_ t: UNNotificationTrigger?) -> Moment? {
        guard let c = (t as? UNCalendarNotificationTrigger)?.dateComponents, let jour = Jour(annee: c.year ?? 0, mois: c.month ?? 0, jour: c.day ?? 0) else { return nil }
        return Moment(jour: jour, heure: c.hour ?? 0, minute: c.minute ?? 0)
    }
}

nonisolated extension Avis {
    /// Tel qu'il voyage dans un message, sous le nom « avis ».
    var mots: [String: String] {
        ["sorte": sorte.rawValue, "societe": societe, "paiement": paiement].compactMapValues { $0 }
    }

    init?(_ contenu: UNNotificationContent) {
        guard let mots = contenu.userInfo["avis"] as? [String: String], let sorte = mots["sorte"].flatMap(Sorte.init(rawValue:)) else { return nil }
        self.init(sorte, societe: mots["societe"], paiement: mots["paiement"])
    }
}
