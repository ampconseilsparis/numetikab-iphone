// Les phrases des quatre pochettes ouvertes.
extension Textes {
    public enum Pochettes {
        private static let semaine = ["Lundi", "Mardi", "Mercredi", "Jeudi", "Vendredi", "Samedi", "Dimanche"]

        /// « Vendredi 18 décembre ». L'année ne se dit que de loin.
        public static func jour(_ j: Jour?, aujourdhui: Jour) -> String {
            guard let j else { return t("Sans date") }
            return t("\(semaine[j.jourDeSemaine - 1]) \(aujourdhui.depuis(j) > 300 ? j.complet : j.long)")
        }
        /// « Novembre », « Novembre 2025 »
        public static func mois(_ j: Jour, aujourdhui: Jour) -> String {
            t(Jour.nom(duMois: j.mois).majuscule + (aujourdhui.depuis(j) > 300 ? " \(j.annee)" : ""))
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

        // MARK: Les documents

        public static let rienTrouve = t("Aucun document ne porte ce nom.")
        public static let courrierSous = t("Je vous l’explique")
    }
}
