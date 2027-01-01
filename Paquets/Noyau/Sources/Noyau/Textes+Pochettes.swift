// Les phrases des quatre pochettes ouvertes.
extension Textes {
    public enum Pochettes {
        private static let semaine = ["Lundi", "Mardi", "Mercredi", "Jeudi", "Vendredi", "Samedi", "Dimanche"]

        /// « Vendredi 18 décembre ». L'année ne se dit que de loin.
        public static func jour(_ j: Jour?, aujourdhui: Jour) -> String {
            guard let j else { return t("Sans date") }
            return t("\(semaine[j.jourDeSemaine - 1]) \(aujourdhui.depuis(j) > 300 ? j.complet : j.long)")
        }
        /// « Novembre », « Novembre 2025 ». `apres` : le mois écrit au-dessus. L'année ne se redit pas tant qu'elle ne change pas.
        public static func mois(_ j: Jour, aujourdhui: Jour, apres: Jour? = nil) -> String {
            let annee = apres.map { $0.annee != j.annee } ?? (aujourdhui.depuis(j) > 300)
            return t(Jour.nom(duMois: j.mois).majuscule + (annee ? " \(j.annee)" : ""))
        }

        // MARK: Les achats

        /// Tout n'est pas arrivé, mais il n'a plus rien à chercher.
        public static let rienDePlus = t("Vous n’avez plus rien à envoyer")
        /// Ce que VoiceOver dit de la case jaune, et de la case pleine.
        public static func montrer(_ nature: Nature, _ nom: String) -> String {
            t("\(nature.estFeminin ? "Photographier la facture" : "Photographier le ticket"), \(nom)")
        }
        public static func voir(_ nature: Nature, _ nom: String) -> String {
            t("\(nature.estFeminin ? "Voir la facture" : "Voir le ticket"), \(nom)")
        }
        public static func manque(_ nature: Nature) -> String { t(nature.estFeminin ? "La facture manque" : "Le ticket manque") }
        public static func arrivees(_ n: Int, sur total: Int) -> String { t("\(n) \(n > 1 ? "factures arrivées" : "facture arrivée") sur \(total)") }

        /// Ses propres factures, au bout de la liste des achats.
        public static let vosVentes = t("Vos factures de vente")

        // MARK: Les achats, par fournisseur

        public static func fournisseurs(_ n: Int) -> String { Textes.nombre(n, "fournisseur", "fournisseurs") }
        /// Sous la bande : par où commencer.
        public static func gros(_ n: Int) -> String { t("\(n) fournisseurs en font plus de la moitié") }
        public static let demandees = t("Déjà demandées")
        public static func demandee(_ nature: Nature) -> String { t(nature.estFeminin ? "Déjà demandée" : "Déjà demandé") }
        /// « 3 à envoyer, 17 demandées »
        public static func resume(_ n: Int, demandees d: Int) -> String { t("\(n) à envoyer, \(d) \(d > 1 ? "demandées" : "demandée")") }
        /// « 20 factures, par carte »
        public static func factures(_ n: Int, _ nature: Nature, _ moyen: String?) -> String {
            let quoi = Textes.Accueil.factures(n, nature, nil)
            return moyen.map { t("\(quoi), \($0)") } ?? quoi
        }
        /// « Vendredi 18 », sous le nom de son mois.
        public static func jourDuMois(_ j: Jour) -> String { t("\(semaine[j.jourDeSemaine - 1]) \(j.numero)") }
        /// « 12 décembre, par carte »
        public static func quand(_ j: Jour?, _ moyen: String?) -> String {
            guard let j else { return moyen.map(t) ?? "" }
            return t(moyen.map { "\(j.long), \($0)" } ?? j.long)
        }
        /// La page du bilan ne montre que les premiers.
        public static func autres(_ n: Int) -> String { t("Voir les \(n) autres dans Achats") }
        public static let lireLeMail = t("Lire le mail")

        // MARK: Les documents

        public static let rienTrouve = t("Aucun document ne porte ce nom.")
        public static let courrierSous = t("Je vous l’explique")
    }
}
