// Toutes les phrases de l'application sont ici, et nulle part ailleurs (`outils/phrases.py` le vérifie).
//
// Pour écrire : des phrases courtes, comme on parle. Un bouton dit ce qu'il fait. Pas de majuscules pour une étiquette,
// pas de point médian, pas de flèche, pas de tiret long. Les espaces insécables se posent tout seuls.

import Foundation

/// Pose les espaces qui ne se coupent pas : devant « ? ! : ; € % », entre un nombre et ce qu'il compte, devant celui qui finit une phrase,
/// et à côté d'une majuscule seule : « Bonjour ! À / quelle adresse » et « votre ticket / Z de novembre » se lisent mal.
func t(_ texte: String) -> String {
    var sortie = ""
    let c = Array(auCabinet(texte))
    for (i, x) in c.enumerated() {
        guard x == " " else { sortie.append(x); continue }
        let apres = i + 1 < c.count ? c[i + 1] : " ", avant = i > 0 ? c[i - 1] : " "
        let compte = avant.isNumber && (apres.isLetter || apres.isNumber), minutes = avant == "h" && apres.isNumber
        // « À quelle » commence une phrase : la lettre reste avec la suite. « ticket Z » : avec le mot d'avant.
        let seule = avant.isUppercase && (i < 2 || c[i - 2] == " ") && !(i > 2 && c[i - 3].isLetter)
        let finale = avant.isLetter && apres.isUppercase && (i + 2 == c.count || !(c[i + 2].isLetter || c[i + 2] == "’"))
        sortie += "?!:;€%»".contains(apres) || avant == "«" || compte || minutes || seule || finale || finit(c, i + 1) ? Typo.fixe : " "
    }
    return sortie
}

/// Une société sans responsable nommé est suivie par « Le cabinet » : « Dites-le à Le cabinet » se lit « Dites-le au cabinet ».
private func auCabinet(_ texte: String) -> String {
    guard texte.contains(Textes.leCabinet) else { return texte }
    var suites = texte.components(separatedBy: Textes.leCabinet)[...], sortie = suites.removeFirst()
    for suite in suites {
        let mot = sortie.split(separator: " ").last ?? ""
        if let joint = ["à": "au", "À": "Au", "de": "du", "De": "Du"][mot], sortie.last == " " {
            sortie.removeLast(mot.count + 1)
            sortie += joint + " cabinet"
        } else if let fin = mot.last, !".!?«\n".contains(fin) {
            sortie += "le cabinet"
        } else {
            sortie += Textes.leCabinet      // il commence la phrase
        }
        sortie += suite
    }
    return sortie
}

/// Vrai si un nombre commence ici et finit la phrase : « J'en vois 4, », « reçu le 8 ? ».
private func finit(_ c: [Character], _ debut: Int) -> Bool {
    var fin = debut
    while fin < c.count, c[fin].isNumber || (fin > debut && c[fin] == "," && fin + 1 < c.count && c[fin + 1].isNumber) { fin += 1 }
    guard fin > debut else { return false }
    return fin == c.count || ",.;:!?".contains(c[fin]) || (c[fin] == " " && fin + 1 < c.count && "?!:;»".contains(c[fin + 1]))
}

public enum Textes {
    public static let application = "NumetiKab"
    static let leCabinet = "Le cabinet"

    // MARK: Partout

    public static let fermer = "Fermer"
    public static let annuler = "Annuler"
    public static let retour = "Retour"
    public static let changer = "Changer"
    public static let continuer = "Continuer"
    public static let envoyer = "Envoyer"
    public static let reessayer = "Réessayer"
    public static let effacer = "Effacer"
    public static let euros = "€"
    public static func bonjour(_ prenom: String) -> String { t("Bonjour \(prenom)") }
    public static func initiale(_ nom: String) -> String { String(nom.prefix(1)).uppercased() }

    static func nombre(_ n: Int, _ un: String, _ plusieurs: String) -> String { t("\(Montant.milliers(n))\(Typo.fixe)\(n > 1 ? plusieurs : un)") }
    public static func papiers(_ n: Int) -> String { nombre(n, "papier", "papiers") }
    /// Un nom propre reste sur une seule ligne.
    static func entier(_ nom: String) -> String { nom.replacing(" ", with: Typo.fixe) }

    /// « le 4 décembre », « à 14 h 02 » si c'est aujourd'hui.
    public static func quand(_ m: Moment, aujourdhui: Jour, court: Bool = false) -> String {
        m.jour == aujourdhui ? t("à \(m.horloge)") : t("le \(court ? m.jour.court : m.jour.long)")
    }

    // MARK: Entrer

    public enum Acces {
        public static let mail = "Votre adresse mail"
        public static let exemple = "nadia@exemple.fr"
        public static let recevoir = "Recevoir mon code"
        public static let code = "Le code à six chiffres"
        public static let valable = t("Il marche pendant dix minutes.")
        public static let renvoyer = "Renvoyer un code"
        public static let autreAdresse = "Changer d’adresse"
        public static func depuis(_ annee: Int) -> String { t("Avec le cabinet depuis \(annee)") }
        public static func suivie(par prenom: String) -> String { t("\(prenom) suit vos comptes") }
        public static func ouvert(par cabinet: String) -> String { t("Accès ouvert par \(Textes.entier(cabinet))") }
        /// Comment cet iPhone reconnaît la personne : tous n'ont pas Face ID.
        public enum Moyen: Hashable, Sendable { case visage, doigt, code }
        public static func entrer(_ m: Moyen) -> String {
            switch m {
            case .visage: "Entrer avec Face ID"
            case .doigt: "Entrer avec Touch ID"
            case .code: "Entrer"
            }
        }
        public static let raison = t("Pour ouvrir vos comptes.")
        public static let ferme = "Accès fermé"
        public static func rouvrir(_ cabinet: String) -> String { t("Pour le rouvrir, écrivez à \(cabinet.isEmpty ? "votre cabinet" : Textes.entier(cabinet)).") }
        public static let miseAJour = "Mettre à jour"
        public static let miseAJourPourquoi = t("Celle-ci ne sait plus parler avec le cabinet. La nouvelle est prête.")
    }

    // MARK: Factures

    public enum Factures {
        public static let rubrique = "À envoyer"
        public static let dejaLa = "Déjà là"
        public static func dejaLa(_ n: Int) -> String { t(n > 1 ? "\(n) papiers déjà là" : n == 1 ? "1 papier déjà là" : dejaLa) }
        public static func dontSansVous(_ n: Int) -> String { n > 0 ? t(n > 1 ? "Dont \(n) arrivés sans vous" : "Dont 1 arrivé sans vous") : "" }
        /// Ce qu'il a dit ne pas avoir se retrouve au même endroit : la ligne le dit.
        public static func sousDejaLa(_ m: MoisEnCours) -> String {
            m.expliques == 0 ? dontSansVous(m.sansVous) : t(m.recus > 0 ? "Et \(m.expliques) que vous n’avez pas" : "\(m.expliques) que vous n’avez pas")
        }
        public static func pasLes(_ n: Int) -> String { t(n > 1 ? "Ceux que vous n’avez pas" : "Celui que vous n’avez pas") }
        // Les genres, au-dessus de la liste
        public static let tout = "Tout"
        public static let genreBanque = "Banque"
        public static let genreCaisse = "Caisse"
        public static let genreAchats = "Achats"
        public static let genreVentes = "Ventes"
        public static let genreDocuments = "Documents"
        public static let genreAutres = "Autres"
        /// « Payée par carte »
        public static func payee(_ n: Nature, _ moyen: String) -> String { t("\(n.estFeminin ? "Payée" : "Payé") \(moyen)") }
        public static let photo = "Prendre une photo"
        /// « Prendre les 3 en photo ». Au-delà de neuf, elles se prennent une par une, pas d'un coup.
        public static func photos(_ n: Int) -> String { (2...9).contains(n) ? t("Prendre les \(n) en photo") : photo }
        public static let autrement = "Autrement"
        public static let aujourdhui = "Aujourd’hui"
        public static let hier = "Hier"

        public static func avancee(recus: Int, attendus: Int, sansVous: Int, expliques: Int) -> String {
            let fin = expliques > 0 ? ", " + Textes.nombre(expliques, "expliqué", "expliqués") : sansVous > 0 ? ", dont \(sansVous) sans vous" : ""
            return t("\(Textes.nombre(recus, "papier reçu", "papiers reçus")) sur \(attendus)\(fin)")
        }

        /// Ce que donneront le mois prochain les fournisseurs confiés à l'application.
        public static func promesse(mois: Int, _ n: Int, sur attendus: Int) -> String {
            t("En \(Jour.nom(duMois: mois)), \(Textes.papiers(n)) sur \(attendus) \(n > 1 ? "viendront" : "viendra") sans vous")
        }

        /// Ce que c'est, en toutes lettres : « Relevé de banque », « Ticket Z de la caisse ».
        public static func genre(_ f: Fournisseur) -> String {
            let n = f.manquants.count
            return switch f.nature {
            case .releve: t(n > 1 ? "\(n) relevés de banque" : "Relevé de banque")
            case .ticketZ: t(n > 1 ? "\(n) tickets Z de la caisse" : "Ticket Z de la caisse")
            default: nom(f.nature)
            }
        }
        public static func achats(_ n: Int) -> String { Textes.nombre(n, "facture d’achat", "factures d’achat") }
        /// Sous un document que le cabinet demande : ce qu'il en dit, en une phrase. Sinon, qui le demande.
        public static func pourquoi(_ f: Fournisseur, _ collaborateur: String) -> String { phrase(f.mot) ?? phrase(f.ou) ?? demande(par: collaborateur) }
        /// Sous un papier à envoyer : ce que le cabinet en dit quand il le redemande. Sinon, lequel chercher.
        public static func sous(_ f: Fournisseur, mois: Int) -> String { phrase(f.mot) ?? resume(f, mois: mois) }
        /// La première phrase, sans son point.
        private static func phrase(_ texte: String?) -> String? {
            let ligne = texte?.split(whereSeparator: \.isNewline).first ?? "", debut = ligne.firstRange(of: ". ").map { ligne[..<$0.lowerBound] } ?? ligne
            return debut.isEmpty ? nil : String(debut.last == "." ? debut.dropLast() : debut)
        }
        public static func ecrit(_ collaborateur: String) -> String { t("\(collaborateur) vous écrit") }
        public static func demande(par collaborateur: String) -> String { t("Demandé par \(collaborateur)") }
        public static let sansExplication = t("Si vous ne savez pas où le trouver, posez-nous la question.")
        public static func voirAutres(_ n: Int) -> String { t(n > 1 ? "Voir les \(n) autres" : "Voir l’autre") }

        /// Ce qu'il faut chercher : « Banque des Lilas, tout décembre », « 3 factures, les 4, 11 et 18 décembre ».
        public static func resume(_ f: Fournisseur, mois: Int) -> String {
            let l = f.manquants, jours = l.compactMap(\.jour)
            if f.nature.duMois { return duMois(f, jours, mois: mois) }
            if l.count > 1 {
                let combien = t(f.nature == .ticket ? "\(l.count) tickets" : "\(l.count) factures")
                return dates(jours).map { combien + ", " + $0 } ?? combien
            }
            return [l.first?.jour.map { t("Le \($0.long)") } ?? nom(f.nature), l.first?.moyen].compactMap { $0 }.joined(separator: ", ")
        }

        /// « les 4, 11 et 18 décembre ». Au-delà de quatre, ou sur deux mois, la page le dit mieux.
        private static func dates(_ jours: [Jour]) -> String? {
            guard (2...4).contains(jours.count), let dernier = jours.last, jours.allSatisfy({ $0.memeMois(dernier) }) else { return nil }
            return t("les " + jours.dropLast().map(\.numero).joined(separator: ", ") + " et " + dernier.long)
        }

        /// « tout décembre », « novembre et décembre », « depuis octobre »
        private static func duMois(_ f: Fournisseur, _ jours: [Jour], mois: Int) -> String {
            let quand: String
            if let premier = jours.first, let dernier = jours.last, jours.count > 1 {
                quand = jours.count == 2 ? "\(Jour.nom(duMois: premier.mois)) et \(Jour.nom(duMois: dernier.mois))" : "depuis \(Jour.nom(duMois: premier.mois))"
            } else {
                quand = "tout \(Jour.nom(duMois: jours.first?.mois ?? mois))"
            }
            return t(f.nature == .releve ? "\(f.nom), \(quand)" : quand.majuscule)
        }

        private static func plusieurs(_ n: Nature) -> String { n == .ticketZ ? t("Tickets Z") : "Relevés" }

        /// « Début février, je vous demanderai votre relevé et votre ticket Z de janvier. »
        public static func prochaine(_ m: MoisEnCours) -> String? {
            guard let d = m.demande else { return nil }
            let quoi: [String] = [(Nature.releve, d.releves), (.ticketZ, d.caisses)].compactMap { n, combien in
                combien == 0 ? nil : combien == 1 ? "votre " + nom(n).minuscule : "vos " + plusieurs(n).minuscule
            }
            return t("Début \(Jour.nom(duMois: d.le.mois)), je vous demanderai \(quoi.joined(separator: " et ")) \(de(d.mois)).")
        }

        /// « de décembre », « d'avril »
        public static func de(_ mois: Int) -> String {
            let nom = Jour.nom(duMois: mois)
            return (["a", "o"].contains { nom.simplifie.hasPrefix($0) } ? "d’" : "de ") + nom
        }

        public static func nom(_ n: Nature) -> String {
            switch n {
            case .facture: "Facture"
            case .ticket: "Ticket"
            case .releve: "Relevé"
            case .devis: "Devis"
            case .courrier: "Courrier"
            case .ticketCarte: "Ticket de carte"
            case .ticketZ: t("Ticket Z")
            case .document: "Document"
            }
        }

        public static let ouTrouver = t("Où la trouver ?")
        public static let ouTrouverLe = t("Où le trouver ?")
        public static let uneSeulePhoto = "Photo"
        public static let choisirFichier = "Choisir le fichier"
        public static let leReleve = "Le relevé"
        public static let pasLa = "Je ne l’ai pas"
        public static func recue(_ nature: Nature, _ quand: String) -> String { t("\(nature.estFeminin ? "Reçue" : "Reçu") \(quand)") }
        public static func retrouvee(_ nature: Nature, _ ou: String) -> String { t("\(nature.estFeminin ? "Retrouvée" : "Retrouvé") \(ou)") }
        /// Prise, mais pas encore arrivée au cabinet.
        public static func partira(_ nature: Nature) -> String { nature.estFeminin ? "Partira toute seule" : "Partira tout seul" }

        /// Au-dessus des papiers d'un même jour, ou d'un même mois : « Aujourd'hui », « Décembre 2026 ».
        public static func groupe(_ jour: Jour, aujourdhui auj: Jour) -> String {
            switch auj.depuis(jour) {
            case ...0: return aujourdhui
            case 1: return hier
            default:
                let mois = Jour.nom(duMois: jour.mois)
                return mois.prefix(1).uppercased() + mois.dropFirst() + (jour.annee == auj.annee ? "" : t(" \(jour.annee)"))
            }
        }
        /// « Votre photo, 4 déc. »
        public static func sousPapier(_ p: Papier) -> String { t("\(Envoi.origine(p.origine)), \(p.jour.court)") }

        public static let sansVous = "Arrivés sans vous"
        public static let aussi = "Je peux aussi m’occuper de"

        public static func suite(_ prenom: String) -> String { t("\(prenom) prend la suite") }
        /// « Votre TVA de décembre part le 25 janvier : 1 842 €. »
        public static func tva(_ e: Echeance, previent: Bool) -> String {
            let combien = e.estime == true ? ", environ \(e.montant.rond)." : " : \(e.montant.rond)."
            return t("Votre \(e.nom) part le \(e.jour.long)\(combien)\(previent ? " Je vous préviens la veille." : "")")
        }
        /// Rien à payer, ou un montant qu'on ne sait pas encore : seul le dernier jour de la déclaration est sûr.
        public static func declaration(le jour: Jour) -> String { t("Votre déclaration de TVA part le \(jour.long) au plus tard.") }
        public static func complet(mois: Int) -> String { t("Le mois \(de(mois)) est complet. Je vous préviens s’il manque autre chose.") }

        public static let chercher = "Un fournisseur, un montant"
        public static let rienTrouve = t("Rien ne correspond. Essayez un montant.")

        public static let videRecuSous = t("Prenez le premier en photo, vous verrez où il en est.")
        public static func attendReseau(_ n: Int) -> String { t(n > 1 ? "\(n) papiers attendent le réseau" : "1 papier attend le réseau") }
        public static let partiraSeul = t("Rien à refaire. Ils partiront tout seuls.")
        public static let partiraSeulUn = t("Rien à refaire. Il partira tout seul.")
        public static func listeDu(_ m: Moment, aujourdhui: Jour) -> String {
            m.jour == aujourdhui ? t("La liste de ce matin, \(m.horloge)") : t("La liste du \(m.jour.long)")
        }
    }

    // MARK: Le rappel de la semaine

    public enum Rappels {
        public static let titre = t("Quand vous le rappeler ?")
        public static let valider = "Garder ce rappel"

        public static func nom(_ r: Rappel) -> String {
            switch r {
            case .lundi: t("Lundi à \(heure(r))")
            case .dimanche: "Dimanche soir"
            case .mensuel: "Une fois par mois"
            case .jamais: "Jamais"
            }
        }

        public static func detail(_ r: Rappel) -> String {
            switch r {
            case .lundi: t("Un seul message, avec ce qui manque. Rien si tout est là.")
            case .dimanche: t("À \(heure(r)). Un seul message, avec ce qui manque. Rien si tout est là.")
            case .mensuel: t("Le 5, à \(heure(r)). Un seul message, avec ce qui manque.")
            case .jamais: t("Je n’envoie rien. Tout reste ici, quand vous ouvrez l’application.")
            }
        }

        /// Il les a refusés dans les réglages de l'iPhone.
        public static let bloque = "Bloqué"
        public static let bloques = t("Votre iPhone bloque mes messages. Autorisez-les dans ses réglages, et je m’occupe du reste.")
        public static let reglages = "Ouvrir les réglages"

        private static func heure(_ r: Rappel) -> String { "\(r.heure ?? 0) h" }
    }

    // MARK: Je ne l'ai pas

    public enum SansPapier {
        public static func titre(_ f: Fournisseur, _ p: Paiement, mois: Int) -> String {
            f.nature == .document ? t(f.nom) : t("\(f.nom), \(p.montant?.complet ?? Jour.nom(duMois: p.jour?.mois ?? mois))")
        }

        public static func nom(_ m: Motif, _ nature: Nature) -> String {
            let e = nature.estFeminin ? "e" : "", la = nature.estFeminin ? "la" : "le"
            return switch m {
            case .dejaEnvoyee: "Je l’ai déjà envoyé\(e)"
            case .perdue: "Je l’ai perdu\(e)"
            case .personnelle: "Ce n’est pas pour la société"
            case .remboursement: "C’est un remboursement"
            case .inconnue: "Je ne reconnais pas ce paiement"
            case .sansFacture: nature == .document ? "Je n’en ai pas" : "Je n’ai rien d’autre"
            case .ouTrouver: "Je ne sais pas où \(la) trouver"
            case .tousLesJours: "Je n’ai que ceux de chaque jour"
            case .sansCaisse: "Je n’ai plus cette caisse"
            case .sansTicketZ: "Je ne peux pas l’avoir"
            }
        }

        public static func suite(_ m: Motif, _ nature: Nature, collaborateur c: String) -> String {
            switch m {
            case .sansFacture where nature == .document: t("Je préviens \(c), qui verra avec vous comment faire.")
            case .dejaEnvoyee: t("Je cherche dans tout ce que vous m’avez envoyé : photos, mails et fichiers.")
            case .perdue: t("Je prépare un mail pour demander un double. Vous n’aurez qu’à l’envoyer.")
            case .personnelle: t("Je la note en dépense personnelle. Rien d’autre à envoyer.")
            case .remboursement: t("Je le classe en remboursement. Rien d’autre à envoyer.")
            case .inconnue: t("\(c) est au courant. Si c’est une fraude, prévenez aussi votre banque.")
            case .sansFacture: t("Attention, la TVA ne pourra pas être récupérée. En cas de contrôle, la dépense peut être refusée.")
            case .ouTrouver: t("Je vous montre où, étape par étape.")
            case .tousLesJours: t("Ils suffisent. Prenez-les tous en photo, je fais le total.")
            case .sansCaisse: t("Je le note, et je ne vous demande plus ce ticket.")
            case .sansTicketZ: t("Ce ticket prouve vos ventes. Sans lui, en cas de contrôle, les impôts peuvent les recalculer. \(c) regarde avec vous.")
            }
        }

        public static func bouton(_ m: Motif, _ nature: Nature, collaborateur c: String) -> String {
            switch m {
            case .sansFacture where nature == .document: t("Prévenir \(c)")
            case .dejaEnvoyee: "Chercher"
            case .perdue: "Préparer le mail"
            case .personnelle, .remboursement, .sansCaisse: "C’est noté"
            case .inconnue: t("Prévenir \(c)")
            case .sansFacture, .sansTicketZ: "Je sais, continuer sans"
            case .tousLesJours: "Les prendre en photo"
            case .ouTrouver: "Me montrer"
            }
        }

        /// Le mail au fournisseur, pour un papier perdu.
        public static func objetDouble(_ jour: Jour?, societe: String) -> String {
            jour.map { t("Double de votre facture du \($0.complet) pour \(societe)") } ?? t("Double d’une facture pour \(societe)")
        }
        public static func corpsDouble(_ jour: Jour?, _ montant: Montant?, reponse: String, signature: String) -> String {
            let laquelle = [jour.map { "du \($0.complet)" }, montant.map { "de \($0.complet)" }].compactMap { $0 }.joined(separator: ", ")
            return [Bilan.bonjourMail, t("Pouvez-vous m’envoyer le double de votre facture \(laquelle) ?"), Bilan.repondre(reponse), signature].compactMap { $0 }.joined(separator: "\n\n")
        }

        /// Ce qui reste écrit sur la ligne ensuite.
        public static func etat(_ m: Motif, _ nature: Nature, collaborateur c: String) -> String {
            switch m {
            case .sansFacture where nature == .document: t("\(c) est au courant")
            case .dejaEnvoyee: "Je cherche encore"
            case .perdue: "Double à demander"
            case .personnelle: "Dépense personnelle"
            case .remboursement: "Remboursement"
            case .inconnue: "Paiement non reconnu"
            case .sansFacture: "Sans facture, sans TVA"
            case .ouTrouver: "Je vous montre où"
            case .tousLesJours: "Un ticket par jour"
            case .sansCaisse: "Plus de caisse"
            case .sansTicketZ: "Sans ticket Z"
            }
        }
    }

    // MARK: Envoyer

    public enum Envoi {
        public static let appareil = "Appareil photo"
        public static let prendre = "Prendre"
        public static let prendreLong = "Prendre la photo"
        // La prochaine photo : la suite du même papier, ou un autre.
        public static func page(_ n: Int) -> String { t("Page \(n)") }
        public static let autreFacture = "Autre facture"
        public static func pages(_ n: Int) -> String { Textes.nombre(n, "page", "pages") }
        /// Sous « Envoyer » : « 3 factures »
        public static func combien(_ n: Int, _ nature: Nature) -> String { nature == .ticketZ ? Textes.nombre(n, "ticket", "tickets") : Textes.nombre(n, "facture", "factures") }
        public static func envoyerLong(_ n: Int, _ nature: Nature) -> String { n > 1 ? t("Envoyer les \(combien(n, nature))") : "Envoyer maintenant" }
        /// « 3 pages prises », « 4 photos prises », « 2 factures, 4 pages »
        public static func prises(_ papiers: Int, photos: Int) -> String {
            if papiers == photos { return Textes.nombre(photos, "photo prise", "photos prises") }
            return papiers == 1 ? Textes.nombre(photos, "page prise", "pages prises") : Textes.nombre(papiers, "facture", "factures") + ", " + pages(photos)
        }
        public static let encore = "Encore une photo"
        public static let effacerDerniere = "Effacer la dernière"
        public static func effacer(_ n: Int) -> String { n > 1 ? "Tout effacer" : t("L’effacer") }
        /// En bas d'une page : « Page 1 sur 3 », et ce qui continue sur la suivante.
        public static func page(_ n: Int, sur: Int) -> String { t("Page \(n) sur \(sur)") }
        public static let aReporter = "À reporter"
        /// « Primeurs Lacroix, Froid Express et 2 autres »
        public static func noms(_ tous: [String]) -> String {
            var vus: [String] = []
            for n in tous where !vus.contains(n) { vus.append(n) }
            guard vus.count > 2 else { return vus.joined(separator: " et ") }
            return "\(vus[0]), \(vus[1]) et " + Textes.nombre(vus.count - 2, "autre", "autres")
        }
        public static let suivante = "Photo suivante"
        public static let fichierSuivant = "Fichier suivant"
        public static let derniere = "C’était la dernière"
        public static let terminer = "Terminer"
        public static let transmettre = "Envoyer à quelqu’un"
        public static let uneQuestion = "Une question"

        public static func papiers(_ n: Int) -> String { Textes.papiers(n) }
        public static func baisse(_ tva: Montant) -> String { t("Votre TVA à payer baisse de \(tva.rond)") }
        /// Ce que couvre un relevé ou un ticket Z : « Du 1er au 31 décembre », « Jusqu'au 31 décembre », « Le 5 décembre ».
        public static func periode(_ n: Nature, _ debut: Jour?, _ fin: Jour) -> String {
            guard let debut, debut != fin else { return t(n == .releve ? "Jusqu’au \(fin.long)" : "Le \(fin.long)") }
            return t("Du \(debut.memeMois(fin) ? debut.numero : debut.long) au \(fin.long)")
        }
        public static let tva = "TVA"
        public static let total = "Total payé"
        public static let du = "Du"
        public static let au = "Au"
        public static let sansMontant = "Sans montant"

        /// Le client n'en voit que deux : elle est au cabinet, puis elle est en face de son paiement.
        public static func etape(_ e: Etape, _ nature: Nature, plusieurs: Bool = false) -> String {
            let fin = (nature.estFeminin && !plusieurs ? "e" : "") + (plusieurs ? "s" : "")
            return (e == .rapprochee ? "Rapproché" : "Reçu") + fin
        }
        /// Un document que le cabinet attendait, ou qu'il a reconnu. Il est à sa place : il n'y a rien à rapprocher.
        public static func estReconnu(_ p: Papier) -> Bool { p.nature == .document && p.etat == etape(.recue, .document) }
        /// Où il en est, au bout de sa ligne.
        public static func ou(_ p: Papier) -> String { p.etat ?? (p.nature == .document ? "Je le trie" : etape(p.etape, p.nature)) }
        /// Un document que personne n'attendait porte le nom de ce qu'il est.
        public static func nom(_ d: SorteDeDocument) -> String {
            switch d {
            case .kbis: "Kbis"
            case .carteGrise: "Carte grise"
            case .rib: "RIB"
            case .vigilance: "Attestation de vigilance"
            case .fiscale: "Attestation fiscale"
            case .assurance: "Attestation d’assurance"
            case .location: "Contrat de location"
            case .pret: "Contrat de prêt"
            case .bail: "Bail"
            case .identite: "Pièce d’identité"
            case .statuts: "Statuts"
            case .assemblee: "Procès-verbal"
            case .cfe: "Avis de CFE"
            case .fonciere: "Avis de taxe foncière"
            case .contrat: "Contrat"
            case .attestation: "Attestation"
            }
        }
        public static let enCours = "en cours"
        public static func quand(_ m: Moment, aujourdhui: Jour) -> String { Textes.quand(m, aujourdhui: aujourdhui, court: true) }
        public static func du(_ nature: Nature, _ jour: Jour) -> String { t("\(Factures.nom(nature)) du \(jour.long)") }
        /// « Relevé de décembre », « Ticket Z de décembre »
        public static func duMois(_ n: Nature, _ mois: Int) -> String { t("\(Factures.nom(n)) \(Factures.de(mois))") }
        /// Tout le mois, ou le jour écrit dessus.
        public static func quoi(_ n: Nature, _ debut: Jour?, _ fin: Jour) -> String {
            Lecture.couvreUnMois(n, debut, fin) ? duMois(n, Jour.mois(de: debut, a: fin).mois) : du(n, fin)
        }
        public static let totalCourt = "Total"
        public static let aPayer = "À payer"
        public static let montant = "Montant"
        /// Sous « Rapprochée », tant que ce n'est pas payé.
        public static func prevu(_ jour: Jour) -> String { t("le \(jour.court)") }
        public static func achats(_ annee: Int) -> String { t("Achats \(annee)") }
        /// « Reçues » : quand on parle de plusieurs factures.
        public static func etapeFactures(_ e: Etape) -> String { e == .rapprochee ? "Rapprochées" : "Reçues" }

        public static let comptee = "Comptée en"
        public static let payee = "Payée"
        /// Un document n'a pas de date à lui : celle de son arrivée se lit déjà sur sa route.
        public static func description(_ p: Papier) -> String {
            p.nature == .document ? origine(p.origine) : t("\(quoi(p.nature, p.debut, p.jour)), \(origine(p.origine).minuscule)")
        }
        public static func origine(_ o: Papier.Origine) -> String {
            switch o {
            case .photo: "Votre photo"
            case .mail: "Arrivé par mail"
            case .fichier: "Votre fichier"
            case .partage: "Partagé par vous"
            case .electronique: "Facture électronique"
            case .site: "Prise sur son site"
            case .caisse: "Venu de la caisse"
            case .vous: "Faite par vous"
            }
        }

        // Autrement
        public static let mesPhotos = "Mes photos"
        public static let mesPhotosSous = "Celles que vous avez déjà prises"
        public static let unFichier = "Un fichier"
        public static let unFichierSous = "PDF, relevé de la banque, toute une année"
        public static let unMail = "Un mail"
        public static func unMailSous(_ adresse: String) -> String { t("Transférez-le à \(adresse)") }

        // Un doute
        public static func laquelle(_ n: Int, _ nature: Nature) -> String {
            t(n > 1 ? (nature.estFeminin ? "C’est laquelle ?" : "C’est lequel ?") : nature.duMois ? "C’est bien celui-ci ?" : "C’est pour ce paiement ?")
        }
        /// Sous un paiement possible : « Payé le 4 décembre, par carte ».
        public static func paye(_ p: Paiement) -> String {
            [p.jour.map { "Payé le \($0.long)" }, p.moyen].compactMap { $0 }.joined(separator: ", ")
        }
        /// Sous une ligne possible : le mois pour un relevé, le paiement pour une facture.
        public static func choix(_ f: Fournisseur, _ p: Paiement) -> String { f.nature.duMois ? duMois(f.nature, p.jour?.mois ?? 1) : paye(p) }
        public static func aucune(_ n: Int, _ nature: Nature) -> String {
            switch n {
            case 1: "Non, un autre papier"
            case 2: nature.estFeminin ? "Aucune des deux" : "Aucun des deux"
            default: "Rien de tout ça"
            }
        }
        public static let garder = "L’envoyer quand même"

        // Un autre mois, ou un morceau du mois
        public static let autreFichier = "Choisir un autre fichier"
        public static func malgreTout(_ mois: Int) -> String { t("C’est bien celui \(Factures.de(mois))") }
        public static func enMorceaux(_ n: Nature) -> String { n == .ticketZ ? "J’en ai un par jour" : "Je l’ai en plusieurs fichiers" }

        public static func pasDansLaListe(_ nature: Nature) -> String { t("Je l’envoie quand même : le cabinet \(nature.estFeminin ? "la" : "le") classera.") }

        // Déjà envoyé, ou à reprendre
        public static let deja = "Déjà envoyé"
        public static let dejaSous = t("C’est le même papier. Rien à refaire.")
        public static func aRefaire(_ n: Int) -> String {
            t(n > 1 ? "\(n) autres sont à reprendre : flous, ou tickets de carte." : "Un autre est à reprendre : flou, ou ticket de carte.")
        }

        // Refusé
        public static func refus(_ r: Noyau.Envoi.Refus) -> String {
            switch r {
            case .tropLourd: "Ce fichier est trop lourd"
            case .tropDePages: t("Ce fichier a plus de 40 pages")
            case .vide: "Ce fichier est vide"
            case .illisible: t("On la reprend ?")
            case .pasPris: t("Le cabinet ne l’a pas pris")
            }
        }
        public static func refusSuite(_ r: Noyau.Envoi.Refus) -> String {
            switch r {
            case .tropLourd: t("Il dépasse 25 Mo. Prenez-le en photo, page par page.")
            case .tropDePages: t("Coupez-le en deux, et envoyez les deux parties.")
            case .vide: t("Rouvrez-le là où vous l’avez trouvé, puis renvoyez-le.")
            case .illisible: t("C’est flou, ou un coin manque.")
            case .pasPris: t("Demandez-lui pourquoi, il vous répondra.")
            }
        }
        public static let reprendre = "Reprendre la photo"
        public static let camera = "Ouvrir les réglages"
        public static let cameraPourquoi = t("L’appareil photo est coupé pour NumetiKab. Il s’ouvre dans les réglages de l’iPhone.")
    }

    // MARK: Le ticket de carte

    public enum TicketCarte {
        public static func manque(_ n: Int) -> String { t(n == 1 ? "Il manque une chose" : n == 2 ? "Il manque deux choses" : "Il manque \(n) choses") }
        public static let pourquoi = t("Ce ticket prouve le paiement, pas l’achat.")
        public static let queCa = t("Vous n’avez que ce ticket ?")
        public static let double = "Demander un double"
        public static let reprendre = "Reprendre"
        public static let jeNaiQueCa = "Je n’ai que ça"
        public static let jeSais = "Je sais, je n’ai que ça"
        /// Ce qui est imprimé sur le ticket dessiné.
        public static let banque = "CARTE BANCAIRE"
        public static let montant = "MONTANT"
        public static let client = "TICKET CLIENT"
        public static let conserver = "À CONSERVER"
        public static let complet = "Tout y est"
        public static let recu = "C’est bien reçu"
        public static let suite = t("Je m’en occupe. Vous n’avez rien à faire.")

        public static func mention(_ m: Lecture.Mention) -> String {
            switch m {
            case .date: "La date"
            case .numero: "Le numéro"
            case .montant: "Le montant"
            case .tva: "La TVA"
            }
        }
        public static func presence(_ m: Lecture.Mention, la: Bool) -> String { t("\(mention(m)) : \(la ? "c’est bon" : "il manque")") }
    }

    // MARK: Passer outre

    public enum Alertes {
        public static let tva = t("La TVA ne pourra pas être récupérée.")
        public static let controle = t("En cas de contrôle, la dépense peut être refusée.")
        public static func relecture(_ c: String) -> String { t("C’est une grosse somme. \(c) regarde avant de continuer.") }
        public static func siRetrouve(_ p: Geste.Piece) -> String {
            switch p {
            case .releve: t("Si vous retrouvez le relevé, envoyez-le et je corrige.")
            case .echeancier: t("Si vous retrouvez l’échéancier, envoyez-le et je corrige.")
            case .factures: t("Si vous retrouvez les factures, envoyez-les et je corrige.")
            case .facture, .chiffres: t("Si vous retrouvez la facture, envoyez-la et je corrige.")
            }
        }
        public static func stock(_ c: String) -> String { t("Si votre stock a changé, votre bénéfice sera faux. \(c) vérifiera avec vous.") }
        public static func caisse(_ c: String) -> String { t("Si vos espèces ont changé, votre caisse sera fausse. \(c) vérifiera avec vous.") }
    }

    // MARK: Le bilan

    public enum Bilan {
        public static func titre(_ annee: Int) -> String { t("Bilan \(annee)") }
        /// Vide quand on ne connaît pas les dépenses de l'année : un pourcentage ne voudrait rien dire.
        public static func pret(_ b: BilanEnCours) -> String? { b.total > .zero ? t("prêt à \(b.pourcentage) %") : nil }
        public static func dit(_ b: BilanEnCours) -> String { pret(b).map { t("Votre bilan \(b.annee) est \($0)") } ?? titre(b.annee) }
        /// Sous « Bilan 2026 », dans la liste des factures.
        public static func sous(_ b: BilanEnCours) -> String {
            pret(b) ?? t(b.aFaire.isEmpty ? "rien à faire" : "\(Textes.nombre(b.aFaire.count, "geste", "gestes")) à faire")
        }
        public static let dabord = "D’abord"
        public static let ensuite = "Ensuite"
        public static func petits(_ n: Int) -> String { t(n > 1 ? "\(n) petits tickets" : "1 petit ticket") }
        public static func petitsTotal(_ m: Montant) -> String { t(", \(m.rond) en tout") }
        public static let mEnPasse = "Je m’en passe"
        public static let petitsSuite = t("Envoyez-les en photo, ou dites que vous vous en passez.")
        public static func commencer(_ g: Geste) -> String { t("Commencer par \(g.enPhrase ?? g.nom)") }
        public static func suivant(_ g: Geste) -> String { t("Continuer avec \(g.enPhrase ?? g.nom)") }
        /// Tout est demandé. `seul` : leurs réponses arrivent au cabinet sans lui.
        public static func fermerSuite(seul: Bool) -> String { t(seul ? "Vous pouvez fermer. Tout se coche ici, sans vous." : "Quand on vous répond, touchez Partager, puis NumetiKab.") }
        public static func complet(_ b: BilanEnCours, _ aujourdhui: Jour) -> String {
            t(b.termine(aujourdhui) ? "Vous n’avez plus rien à faire. Votre bilan arrivera dans Documents." : "C’est à jour. La suite de l’année arrivera ici.")
        }
        public static let rangee = t("C’est rangé. Vous n’avez plus rien à faire.")
        /// L'exercice d'après, en une ligne au bas de la page.
        public static func puis(_ p: BilanEnCours.Puis) -> String {
            t(p.nombre > 0 ? "Ensuite viendra \(p.annee), avec \(Textes.nombre(p.nombre, "facture", "factures")) à retrouver." : "Ensuite viendra \(p.annee).")
        }

        /// « 12 mois, un seul relevé », « 28 factures à télécharger », « 36 factures à photographier »
        public static func resume(_ g: Geste) -> String {
            switch (g.piece, g.genre) {
            case (.releve, _): t("\(g.nombre) mois, un seul relevé")
            case (.echeancier, _): t("\(g.nombre) mois, l’échéancier suffit")
            case (.chiffres, _): t("Deux chiffres à donner")
            case (_, .fichier) where !g.unParUn: t("\(Textes.nombre(g.manquent, "facture", "factures")) à télécharger")
            case (_, .fichier) where g.nombre > 1: t("\(Textes.nombre(g.manquent, "facture", "factures")) à photographier")
            case (_, _) where g.nombre > 1: t("\(Textes.nombre(g.manquent, "facture", "factures")), un seul mail")
            default: g.jour.map { t("Facture du \($0.long)") } ?? "Une facture"
            }
        }

        public static func combien(_ g: Geste) -> String {
            combien([.releve, .echeancier].contains(g.piece) || g.etat == .recu ? g.nombre : g.manquent, g.piece)
        }
        /// « 12 loyers », « 17 factures »
        public static func combien(_ n: Int, _ p: Geste.Piece) -> String {
            switch p {
            case .releve, .echeancier: Textes.nombre(n, "loyer", "loyers")
            case .factures, .facture: Textes.nombre(n, "facture", "factures")
            case .chiffres: ""
            }
        }

        public static func etat(_ g: Geste, aujourdhui: Jour) -> String {
            switch g.etat {
            case nil: resume(g)
            case .attend: partira(g.piece)
            case .force: g.genre == .chiffres ? repris : "Sans facture, sans TVA"
            case .lecture: g.recus.flatMap { $0 > 0 ? recues($0, sur: g.nombre) : nil } ?? "Fichier reçu, on le range"
            case .recu:
                switch g.piece {
                case .releve: "Relevé reçu"
                case .echeancier: "Échéancier reçu"
                case .factures: t("\(g.nombre) factures reçues")
                case .facture: "Double reçu"
                case .chiffres: "C’est noté"
                }
            case .demande:
                g.demandeLe.map { demandeLe($0.jour, aujourdhui: aujourdhui) } ?? "Demandé"
            }
        }

        /// Tout est pris, mais rien n'est encore arrivé au cabinet.
        static func partira(_ p: Geste.Piece) -> String {
            switch p {
            case .factures: "Partiront toutes seules"
            case .facture: Factures.partira(.facture)
            case .releve, .echeancier, .chiffres: Factures.partira(.releve)
            }
        }

        static func demandeLe(_ jour: Jour, aujourdhui: Jour) -> String {
            let n = aujourdhui.depuis(jour)
            return n < 1 ? "Demandé aujourd’hui" : t(n == 1 ? "Demandé hier" : "Demandé il y a \(n) jours")
        }

        public static func parMois(_ g: Geste) -> String { t("\(combien(g)) à retrouver, mois par mois") }
        public static let lettres = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]

        // Le mail prêt
        public static let a = "À"
        public static let objet = "Objet"
        public static let bonjourMail = "Bonjour,"
        public static let repondreA = t("Merci de répondre à")
        /// Vide tant que la société n'a pas son adresse pour les papiers : la réponse arrive alors dans la boîte du client.
        public static func repondre(_ adresse: String) -> String? { adresse.isEmpty ? nil : t("\(repondreA) \(adresse)") }
        public static func signature(_ personne: String, _ societe: String) -> String { t("\(personne), \(societe)") }
        public static func reponse(seul: Bool) -> String { t(seul ? "La réponse arrive ici toute seule." : "Quand il vous répond, touchez Partager, puis NumetiKab.") }
        public static let envoyerMail = "Envoyer le mail"
        public static let reecrire = "Lui réécrire"
        public static func jaRecu(_ p: Geste.Piece) -> String {
            switch p {
            case .releve, .echeancier: "Je l’ai reçu"
            case .factures: "Je les ai reçues"
            case .facture, .chiffres: "Je l’ai reçue"
            }
        }
        public static func jaRetrouve(_ p: Geste.Piece) -> String {
            switch p {
            case .releve, .echeancier: "Je l’ai retrouvé"
            case .factures: "Je les ai retrouvées"
            case .facture, .chiffres: "Je l’ai retrouvée"
            }
        }
        public static func jaDeja(_ p: Geste.Piece) -> String { p == .factures ? "Je les ai déjà" : "Je l’ai déjà" }
        public static let parti = "Le mail est parti"
        public static func attente(_ depuis: Moment, aujourdhui: Jour, seul: Bool) -> String {
            let n = aujourdhui.depuis(depuis.jour)
            return t(n < 1 ? "Aujourd’hui à \(depuis.horloge). " : n == 1 ? "Hier. " : "Il y a \(n) jours. ") + reponse(seul: seul)
        }
        public static let pasEnvoye = t("Je n’ai pas envoyé ce mail")
        public static let changerDAvis = t("Finalement, je m’en occupe")

        // Continuer sans
        public static let continuerSans = "Continuer sans"
        public static let jeSais = "Je sais, continuer sans"
        public static let plusRien = "Je n’aurai rien d’autre"
        public static let jeSaisRien = "Je sais, je n’ai rien d’autre"
        public static func sans(_ p: Geste.Piece) -> String {
            switch p {
            case .releve: t("Vous avez continué sans ce relevé")
            case .echeancier: t("Vous avez continué sans cet échéancier")
            case .factures: t("Vous avez continué sans ces factures")
            case .facture, .chiffres: t("Vous avez continué sans cette facture")
            }
        }
        public static func sansSuite(_ p: Geste.Piece) -> String {
            let le = p == .factures ? "les" : p == .facture ? "la" : "le"
            return t("Si vous \(le) retrouvez, envoyez-\(le). Je corrige, et la TVA se récupère.")
        }

        // Le fichier de l'année
        public static let choisir = "Choisir le fichier"
        public static let autreFichier = "Choisir un autre fichier"
        public static let arrive = "Votre fichier est arrivé"
        public static let onRange = t("On range les factures une par une. Elles se cochent ici au fur et à mesure.")
        public static let ecrire = "Lui écrire"
        public static func recues(_ n: Int, sur total: Int) -> String { t(n > 1 ? "\(n) factures reçues sur \(total)" : "\(n) facture reçue sur \(total)") }
        public static func encore(_ n: Int) -> String { t(n > 1 ? "Il en manque encore \(n)." : "Il n’en manque plus qu’une.") }
        public static func lues(_ n: Int) -> String { t(n > 1 ? "\(n) factures lues" : "\(n) facture lue") }
        public static func manquaient(_ n: Int, _ m: Montant?) -> String { t("\(n) \(n > 1 ? "manquaient" : "manquait")\(m.map { ", " + $0.rond } ?? "")") }
        public static func etaientLa(_ n: Int) -> String { t(n > 1 ? "\(n) étaient déjà là" : "\(n) était déjà là") }

        // Les deux chiffres
        public static func au(_ jour: Jour?) -> String { jour.map { t("Au \($0.long)") } ?? stockEtCaisse }
        private static let stockEtCaisse = "Stock et caisse"
        public static let stock = "Votre stock"
        public static let stockSous = t("Ce que valaient vos marchandises, au prix d’achat.")
        public static let caisse = "Votre caisse"
        public static let caisseSous = t("Les espèces comptées ce soir-là.")
        public static func anDernier(_ m: Montant) -> String { t("L’an dernier : \(m.rond)") }
        public static let repris = t("Repris de l’an dernier, à vérifier")
        public static let photoStock = "Ma liste en photo"
        public static let valider = "C’est bon"
        public static let donner = "Donner mes chiffres"
        public static let jeNeSaisPas = "Je ne sais pas"
        public static let garderAnDernier = "Je sais, garder ceux de l’an dernier"
        public static func enEuros(_ nom: String) -> String { t("\(nom), en euros") }
    }

    // MARK: Documents

    public enum Papiers {
        public static let rubrique = "Documents"
        public static let prets = "Toujours prêts"
        public static let vos = "Vos papiers"
        public static let courrier = "Photographier un courrier"
        public static func partager(_ nom: String) -> String { t("Envoyer : \(nom)") }
        public static let videTitre = "Vos documents arrivent"
        public static func vide(_ c: String) -> String { t("\(c) y met vos bilans, votre Kbis et vos attestations.") }
        public static let rayonVide = t("Rien ici pour l’instant.")
        public static let reserve = "Réservé"
        public static let reserveSous = t("Votre accès sert à envoyer les factures. Les documents restent avec la personne qui dirige la société.")
        public static let clair = "C’est clair"
        public static let voirOriginal = "Voir l’original"
        /// Le nom d'un fichier qui n'en a pas.
        public static let sansNom = "Document"
        public static let fermeSansReseau = t("Il est chez le cabinet. Vérifiez votre connexion, puis réessayez.")
        public static func sansOriginal(_ c: String) -> String { t("Ce papier n’a pas de fichier ici. Demandez-le à \(c).") }
        public static let pasLisible = t("Ce fichier ne se lit pas ici. Envoyez-le pour l’ouvrir dans une autre application.")
    }

    // MARK: Questions

    public enum Questions {
        public static let rubrique = "Questions"
        public static let champ = t("Une question ?")
        public static let maintenant = "Demander"
        public static let prepare = t("Votre réponse se prépare")
        public static func parti(_ c: String) -> String { t("\(c) a votre question.") }
        public static let ici = t("La réponse arrivera ici.")
        /// « Où trouver mon relevé de décembre ? », « Où trouver « Kbis » ? »
        public static func ouTrouver(_ n: Nature, _ mois: Int, chez nom: String? = nil) -> String {
            if n == .document, let nom { return t("Où trouver « \(nom) » ?") }
            return t("Où trouver mon \(Envoi.duMois(n, mois).minuscule)\(nom.map { " chez " + $0 } ?? "") ?")
        }
        /// Une question sur un papier : le client n'a plus qu'à la finir.
        public static func aPropos(_ nom: String) -> String { t("À propos de « \(nom) » : ") }
        public static func photo(_ c: Courrier) -> String { t("Photo d’un courrier. \(c.expediteur), \(c.objet), \(c.sujet)\(c.montant.map { ", " + $0.rond } ?? "")") }
        /// Sous le nom de celui qui écrit : « Rappel de paiement du 6 janvier ».
        public static func courrierDu(_ c: Courrier) -> String { t("\(c.objet) du \(c.jour.long)") }
        public static func videTitre(_ c: String) -> String { t("\(c) vous répond ici") }
        public static let vide = t("Posez votre question comme vous la diriez.")
    }

    // MARK: Votre espace

    public enum Compte {
        public static let titre = "Votre espace"
        public static let rappel = "Le rappel"
        public static let confidentialite = "Ce que devient ce que j’envoie"
        public static let aide = "Aide"
        public static let fermerAcces = "Fermer mon accès"
        public static let fermerTitre = t("Fermer votre accès ?")
        public static let fermerIci = "Sur cet iPhone"
        public static let fermerIciSous = t("Vous pourrez le rouvrir avec votre adresse mail.")
        public static let fermerPartout = "Partout, et effacer mes données"
        public static func fermerPartoutSous(_ cabinet: String) -> String {
            t("Votre adresse, vos téléphones et vos questions s’effacent. Vos factures restent dans votre comptabilité, chez \(Textes.entier(cabinet)).")
        }
        public static func fermerAttente(_ n: Int) -> String {
            t(n > 1 ? "\(n) papiers attendent encore le réseau. Si vous fermez, ils ne partiront pas."
                : "Un papier attend encore le réseau. Si vous fermez, il ne partira pas.")
        }
    }

    // MARK: Envoyer à NumetiKab, depuis une autre application

    public enum Partage {
        public static let iphone = "Votre iPhone"
        public static let cabinet = "Le cabinet"
        /// Le nom du bouton, dans toutes les applications de l'iPhone.
        public static let partager = "Partager"
        public static func combien(_ n: Int) -> String { t("\(n) documents") }

        /// Le nom de son fichier, tel qu'on peut le lire : « releve_decembre.pdf » devient « Releve decembre ».
        public static func nom(_ fichier: String?) -> String {
            guard let fichier else { return document }
            let bout = fichier.lastIndex(of: "."), fin = bout.map { fichier[fichier.index(after: $0)...].lowercased() } ?? ""
            if ["jpg", "jpeg", "png", "heic", "heif", "webp", "tif", "tiff", "gif"].contains(fin) { return "Votre photo" }
            let nom = fichier[..<(bout ?? fichier.endIndex)].replacing("_", with: " ").split(separator: " ").joined(separator: " ")
            return nom.isEmpty || UUID(uuidString: nom) != nil ? document : nom.majuscule
        }
        private static let document = "Votre document"

        // Ce qui n'est pas parti
        public static func pasEntre(_ n: Int) -> String {
            t("Ouvrez NumetiKab, le temps de votre premier code. \(n > 1 ? "Ils partiront tout seuls." : "Il partira tout seul.")")
        }
        public static let pasArrive = "Ce fichier n’est pas arrivé"
        public static let parLApplication = "Passez par l’application"
        public static let parLApplicationSuite = t("Ouvrez NumetiKab, touchez « Fichier », puis « Un fichier ».")
        public static func restes(_ n: Int) -> String { t("\(n) fichiers ne sont pas partis") }
        public static let unParUn = t("Partagez-les un par un, je vous dirai pourquoi.")

        /// Au bout de sa ligne, quand l'agent n'a pas su le reconnaître.
        public static func regarde(_ collaborateur: String) -> String { t("\(collaborateur) regarde") }
    }

    // MARK: Sur l'écran verrouillé. Jamais un nom ni un montant.

    public enum Notification {
        public static let photo = "Prendre en photo"
        public static let plusTard = "Me le redire demain"

        /// Le cabinet envoie les mêmes phrases : elles sont dans `Exemples/contrat-v1/avis.json`.
        public static func ecrire(_ s: Avis.Sorte, manquent n: Int = 0, _ d: Demande? = nil) -> (titre: String, sous: String) {
            switch s {
            case .manque: (t(n > 1 ? "Il manque \(n) papiers" : "Il manque un papier"), t("Une minute suffit, même sans vous asseoir."))
            case .mois: (d.map { t("\(Jour.nom(duMois: $0.mois).majuscule) est terminé") } ?? t("Un mois vient de finir"), duMois(d))
            case .reponse: (t("Votre réponse est là"), t("Elle vous attend dans l’application."))
            case .question: (t("Une question pour vous"), t("Un mot suffit pour y répondre."))
            case .reprendre: (t("Une photo est à reprendre"), t("On ne la lit pas bien. Je vous montre laquelle."))
            case .tva: (t("Votre TVA part demain"), t("Le montant est dans l’application.\(n == 0 ? "" : n == 1 ? " Il manque aussi un papier." : " Il manque aussi \(n) papiers.")"))
            }
        }

        /// « Il me faut le relevé de la banque et le ticket Z de la caisse. »
        private static func duMois(_ d: Demande?) -> String {
            guard let d else { return t("Il me faut le relevé de la banque.") }
            var quoi: [String] = []
            if d.releves > 0 { quoi.append(d.releves == 1 ? "le relevé de la banque" : "les relevés de vos \(d.releves) banques") }
            if d.caisses > 0 { quoi.append(d.caisses == 1 ? "le ticket Z de la caisse" : "les tickets Z de vos \(d.caisses) caisses") }
            return t("Il me faut \(quoi.joined(separator: " et ")).")
        }
    }

    // MARK: Pour lire à voix haute

    public enum Voix {
        public static let viseur = "Ce que voit l’appareil photo"
    }
}

extension String {
    /// La première lettre en minuscule, pour continuer une phrase.
    var minuscule: String { prefix(1).lowercased() + dropFirst() }
    /// Et en majuscule, pour en commencer une.
    var majuscule: String { prefix(1).uppercased() + dropFirst() }
}
