// Les phrases de l'accueil : l'appareil photo, les cartes et les pochettes.
extension Textes {
    public enum Accueil {
        // MARK: L'appareil photo

        public static let fichier = "Fichier"
        public static func ilManque(_ n: Int) -> String { t(n > 1 ? "Il manque \(n) papiers" : "Il manque un papier") }
        public static func sansFacture(_ m: Montant) -> String { t("\(m.rond) payés sans facture") }
        /// Le nombre d'au-dessus ne parle que de ce mois-là.
        public static func pour(_ mois: Int) -> String { t("Pour \(Jour.nom(duMois: mois))") }
        public static let unParUn = t("Montrez-les-moi un par un")
        public static let montrezLe = t("Montrez-le-moi")
        public static let montrezCePapier = t("Montrez-moi ce papier")
        public static func encore(_ n: Int) -> String { t(n > 1 ? "Encore \(n) à me montrer" : "Encore une à me montrer") }
        public static func jeVois(_ nature: Nature) -> String { t(nature.estFeminin ? "Je la vois" : "Je le vois") }
        public static func jenVois(_ n: Int) -> String { t("J’en vois \(n)") }
        public static let bougezPas = t("Ne bougez plus")
        /// Il voit un papier, sans savoir ce que c'est : la photo ne part pas toute seule.
        public static let touchez = t("Touchez le bouton blanc")
        public static func jeLis(_ nature: Nature) -> String { t(nature.estFeminin ? "Je la lis" : "Je le lis") }
        public static func jeLesLis(_ n: Int) -> String { t(n > 1 ? "Je lis vos \(n) fichiers" : "Je lis votre fichier") }
        public static let suivante = t("Vous pouvez continuer")
        public static let floue = t("La photo est floue")
        public static let encoreUneFois = t("Montrez-la encore une fois")
        public static func page(_ n: Int, sur: Int?) -> String { t(sur.map { "Page \(n) sur \($0)" } ?? "Page \(n)") }
        public static let laSuite = t("Montrez-moi la suite")
        public static let pasDeTotal = t("Je ne vois pas le total")
        public static let suiteOuFini = t("Montrez-moi la suite, ou touchez « C’est tout »")
        public static let cEstTout = t("C’est tout")
        public static let courrier = t("Votre courrier")
        public static let courrierSous = t("Montrez-le-moi, je vous l’explique")
        public static let stock = t("Votre liste")
        public static let stockSous = t("Montrez-la-moi, je lis le total")
        public static let sansReseau = t("Pas de réseau")
        public static func partiront(_ n: Int) -> String {
            t(n > 1 ? "\(n) papiers partiront tout seuls" : n == 1 ? "Votre papier partira tout seul" : "Vos photos partiront plus tard")
        }
        public static let ouvre = t("Un instant")
        public static let ouvreSous = t("J’ouvre vos comptes")
        public static let panne = t("Le cabinet ne répond pas")
        public static let panneSous = t("Vos photos partiront plus tard")
        public static let toutEstLa = t("Tout est là")
        public static func resteAFaire(questions: Int, signatures: Int, autres: Int) -> String {
            if questions > 0, signatures > 0 { return t("Une question et une signature") }
            if questions > 0 { return t("Encore une question") }
            if signatures > 0 { return t(signatures > 1 ? "Encore \(signatures) signatures" : "Encore une signature") }
            return t(autres > 1 ? "Encore \(autres) choses à voir" : "Encore une chose à voir")
        }
        public static func merci(_ prenom: String) -> String { t(prenom.isEmpty ? "Merci" : "Merci \(prenom)") }
        public static let plusRien = t("Vous n’avez plus rien à envoyer")
        /// Ses achats n'ont pas encore été lus : ni « merci », ni « tout est là ».
        public static func bonjour(_ prenom: String) -> String { t(prenom.isEmpty ? "Bonjour" : "Bonjour \(prenom)") }
        public static let jePrepare = t("Je prépare votre liste")
        public static let posezIci = t("Posez un papier ici.\nJe le prends tout seul.")
        public static let posezEtTouchez = t("Posez un papier ici,\npuis touchez le bouton blanc.")
        public static let prendre = t("Prendre la photo")
        public static let allerPhoto = t("Appareil photo")
        public static func aMontrer(_ n: Int) -> String { t(n > 1 ? "\(n) papiers à montrer" : "Un papier à montrer") }

        // MARK: Il vient d'être rangé

        public static func rangee(_ nature: Nature, dans pochette: String, plusieurs n: Int = 1) -> String {
            t("\(n > 1 ? "\(n) papiers rangés" : nature.estFeminin ? "Rangée" : "Rangé") dans \(pochette)")
        }
        public static func tva(_ m: Montant) -> String { t("\(m.rond) de TVA récupérés") }
        public static func deja(_ nature: Nature) -> String { t(nature.estFeminin ? "Vous l’aviez déjà envoyée" : "Vous l’aviez déjà envoyé") }
        /// C'est pourtant bien celle-là qu'il veut envoyer.
        public static let renvoyer = "Renvoyer"
        public static func pasDansLaListe(_ nature: Nature) -> String { t(nature.estFeminin ? "Elle n’était pas dans la liste" : "Il n’était pas dans la liste") }
        public static func garde(_ nature: Nature) -> String { t(nature.estFeminin ? "Elle partira avec le réseau" : "Il partira avec le réseau") }

        // MARK: Les cartes

        public static let choisir = "Choisir"
        public static let repondre = "Répondre"
        public static let lire = "Lire"
        public static let voir = "Voir"
        public static let plusTard = t("Plus tard")
        public static func jeLai(_ n: Int) -> String { t(n > 1 ? "Je les ai" : "Je l’ai") }
        public static func jeNeLaiPas(_ n: Int) -> String { t(n > 1 ? "Il m’en manque" : "Je ne l’ai pas") }
        public static let laquelle = t("Laquelle vous manque ?")
        public static let pourquoi = t("Pourquoi ?")
        public static let cEtaitPourQuoi = t("C’était pour quoi ?")
        public static let enPdf = t("en PDF")
        public static func releve(_ banque: String) -> String { t("\(banque), en PDF") }
        public static func caisse(_ nom: String, _ fin: Jour?) -> String {
            guard let fin else { return t(nom) }
            return t("\(nom), du 1er au \(fin.jour)")
        }
        /// « 3 factures, payées par carte »
        public static func factures(_ n: Int, _ nature: Nature, _ moyen: String?) -> String {
            let quoi = n > 1 ? "\(n) \(nature == .ticket ? "tickets" : "factures")" : nature == .ticket ? "Un ticket" : "Une facture"
            guard let moyen else { return t(quoi) }
            return t("\(quoi), \(nature == .ticket ? "payé" : "payée")\(n > 1 ? "s" : "") \(moyen)")
        }
        public static let aLireEntier = t("À lire en entier, puis à signer")
        public static func heures(_ mois: Int) -> String { t("Les heures \(Textes.Factures.de(mois))") }
        public static func heuresSous(_ n: Int) -> String { t(n > 1 ? "\(n) personnes dans votre équipe" : "Une personne dans votre équipe") }
        public static let commeDHabitude = t("Comme d’habitude")
        public static let unChangement = t("Un changement")
        public static func bilan(_ n: Int) -> String { t(n > 1 ? "Il reste \(n) choses à retrouver" : "Il reste une chose à retrouver") }
        public static func carte(_ n: Int, sur total: Int) -> String { t("Carte \(n) sur \(total)") }
        public static func moisComplet(_ mois: Int) -> String { t("\(Jour.nom(duMois: mois).majuscule) est complet") }
        public static func jePreviens(_ mois: Int) -> String { t("Je vous préviens pour \(Jour.nom(duMois: mois))") }

        // MARK: Les pochettes

        public static let releves = "Relevés"
        public static let achats = "Achats"
        public static let documents = "Documents"
        public static let cabinet = "Cabinet"
        public static func pastille(_ n: Int) -> String { t(n > 1 ? "\(n) à voir" : "1 à voir") }
        public static let refermer = "Refermer"

        public static let choisirPdf = t("Choisir le PDF")
        public static let enPhoto = t("En photo")
        public static let photo = "Photo"
        public static func recu(_ nature: Nature) -> String { nature.estFeminin ? "Reçue" : "Reçu" }
        public static func enRoute(_ nature: Nature) -> String { t(nature.estFeminin ? "Elle part" : "Il part") }
        public static let vousNeLavezPas = t("Vous ne l’avez pas")
        public static let dejaLa = t("Déjà là")
        public static let rienDuMois = t("Le cabinet vous préviendra ici quand il aura besoin d’un relevé.")
        public static func ilEnManque(_ n: Int) -> String { t("Il en manque \(n)") }
        public static func toutesArrivees(_ mois: Int?) -> String { t("Toutes vos factures \(mois.map { Textes.Factures.de($0) + " " } ?? "")sont arrivées") }
        public static let rienAchete = t("Aucune facture à envoyer pour le moment")
        public static let listeSePrepare = t("Votre liste se prépare")
        public static let envoyerDeja = t("Vous pouvez déjà envoyer vos factures.")
        public static let aEnvoyer = t("À envoyer")
        public static let toutes = "Toutes"
        public static func sur(_ n: Int, _ total: Int) -> String { t("\(n) sur \(total)") }
        public static func plusRienIci(_ prenom: String) -> String { t(prenom.isEmpty ? "Merci, il ne manque rien." : "Merci \(prenom), il ne manque rien.") }
        public static let ouEstElle = t("Où la trouver ?")
        public static let photographierCette = t("Photographier cette facture")
        public static let voirPapier = t("Voir le papier")
        public static let chercher = t("Kbis, bilan, attestation")
        public static let dossiers = t("Un dossier complet")
        public static let equipe = t("Votre équipe")
        public static let compte = t("Votre compte")
        public static let vousDemande = t("Le cabinet vous demande")
        public static func equipeSous(_ n: Int, _ mois: Int, envoyees: Bool) -> String {
            t(envoyees ? "Heures \(Textes.Factures.de(mois)) envoyées" : "Heures \(Textes.Factures.de(mois)) à envoyer")
        }
    }
}
