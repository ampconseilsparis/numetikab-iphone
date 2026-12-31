// Les phrases d'Argent, d'Équipe et des documents qu'on vous demande.
extension Textes {
    public enum Argent {
        public static let rubrique = "Argent"
        public static func promis(_ m: Montant) -> String { t(m > .zero ? "\(m.rond) sont déjà promis" : "Rien n’est encore promis") }
        /// De quand date le solde : « Hier soir », « Le 11 janvier au soir ».
        public static func calcule(_ jour: Jour, aujourdhui: Jour) -> String {
            switch aujourdhui.depuis(jour) {
            case ...0: t("Aujourd’hui")
            case 1: t("Hier soir")
            default: t("Le \(jour.long) au soir")
            }
        }
        public static func bas(_ m: Montant, _ jour: Jour, ventes: Bool) -> String {
            t(ventes ? "Au plus bas, \(m.rond) le \(jour.long)" : "Sans compter vos ventes, \(m.rond) le \(jour.long)")
        }
        public static func leJour(_ jour: Jour, _ m: Montant) -> String { t("Le \(jour.long), \(m.rond)") }
        public static func ditLaCourbe(_ a: Montant, _ bas: Montant, _ jour: Jour, ventes: Bool) -> String {
            t("\(ventes ? "Votre" : "Sans compter vos ventes, votre") compte passe de \(a.rond) aujourd’hui à \(bas.rond) au plus bas, le \(jour.long).")
        }
        public static func idee(_ g: Idee.Genre) -> String {
            switch g {
            case .verser: "Me verser"
            case .acheter: "Acheter"
            case .embaucher: "Embaucher"
            }
        }
        public static func objet(_ g: Idee.Genre) -> String {
            switch g {
            case .verser: "Je me verse"
            case .acheter: "J’achète"
            case .embaucher: t("Salaire net par mois")
            }
        }
        /// Sous le curseur : ce que l'idée coûte vraiment.
        public static func detail(_ i: Idee) -> String {
            switch i.genre {
            case .verser: t("Des cotisations suivront, environ \(Montant(euros: Int(Double(i.euros) * 0.45)).rond).")
            case .acheter: i.pret ? t("Environ \(Montant(euros: Int(i.mensualite.rounded())).rond) par mois pendant 4 ans.") : t("Payé en une fois, dans deux semaines.")
            case .embaucher: t("La société paie environ \(Montant(euros: Idee.cout(net: i.euros)).rond) par mois, cotisations comprises.")
            }
        }
        public static let enUneFois = "En une fois"
        public static let aCredit = "Sur 4 ans"
        public static func enParler(_ c: String) -> String { t("En parler à \(c)") }
        /// La question envoyée au cabinet, telle que le client la posera.
        public static func question(_ i: Idee) -> String {
            let m = Montant(euros: i.euros).rond
            return switch i.genre {
            case .verser: t("Est-ce que je peux me verser \(m) ce mois-ci ?")
            case .acheter: t(i.pret ? "Est-ce que je peux acheter pour \(m), avec un prêt sur 4 ans ?" : "Est-ce que je peux acheter pour \(m) ?")
            case .embaucher: t("Est-ce que je peux embaucher quelqu’un à \(m) net par mois ?")
            }
        }
        public static func estimation(_ p: Prevision) -> String {
            let ventes = p.avecVentes ? "C’est une estimation, avec vos ventes habituelles." : "C’est une estimation, sans compter vos ventes."
            return t(p.avecTVA ? ventes : ventes + " La TVA à payer n’y est pas.")
        }

        public static let aEncaisser = "À encaisser"
        public static let aPayer = "À payer"
        public static let rienAPayer = t("Rien de connu pour le mois qui vient.")
        public static let sansTVA = t("Votre TVA n’est pas comptée ici : son montant n’est pas encore connu.")
        /// « avant le 4 février », puis « à payer depuis le 8 janvier » une fois le jour passé.
        public static func avant(_ j: Jour, aujourdhui: Jour) -> String { t(j < aujourdhui ? "à payer depuis le \(j.long)" : "avant le \(j.long)") }
        public static let voirFactures = "Voir les factures"
        public static let cacherFactures = "Cacher les factures"
        /// La liste s'arrête à trente : le total compte tout.
        public static let lesAutres = "Les autres"
        public static let relancer = "Relancer"
        public static let relance = "Relancé"
        /// Le mail que le client envoie lui-même à celui qui lui doit de l'argent.
        public static func objetRelance(_ c: Creance) -> String { t("Rappel : \(c.objet)") }
        public static func corpsRelance(_ c: Creance, aujourdhui: Jour, signature: String) -> String {
            if let factures = c.factures, factures.count > 1 {
                let reste = c.montant.centimes - factures.map(\.montant.centimes).reduce(0, +)
                let lignes = factures.map { t("\($0.objet), \($0.montant.complet), à payer avant le \($0.avant.complet)") } + (reste > 0 ? [t("\(lesAutres), \(Montant(centimes: reste).complet)")] : [])
                return [
                    Bilan.bonjourMail, t("Sauf erreur de ma part, ces factures ne sont pas encore payées :"), lignes.joined(separator: "\n"),
                    t("Cela fait \(c.montant.complet) en tout. Pouvez-vous me dire quand vous pensez les régler ?"), signature,
                ].joined(separator: "\n\n")
            }
            let quand = c.avant < aujourdhui ? "Elle était à payer" : "Elle est à payer"
            return [
                Bilan.bonjourMail, t("Sauf erreur de ma part, la facture « \(c.objet) », de \(c.montant.complet), n’est pas encore payée. \(quand) avant le \(c.avant.complet)."),
                t("Pouvez-vous me dire quand vous pensez la régler ?"), signature,
            ].joined(separator: "\n\n")
        }
        public static let voirCalcul = "Voir le calcul"
        public static let cacherCalcul = "Cacher le calcul"

        public static func doublon(_ d: Doublon) -> String { t("\(d.nom) a pris deux fois \(d.montant.rond)") }
        public static func doublonSous(_ d: Doublon) -> String { t("Le \(d.jour.long), sur le même compte.") }
        public static let normal = "C’est normal"
        public static let reclamer = "Réclamer"
        public static func suite(_ s: Doublon.Suite) -> String { s == .normal ? "C’est noté" : t("Vous avez demandé le remboursement") }
        public static func objetDoublon(_ d: Doublon) -> String { t("Paiement pris deux fois le \(d.jour.complet)") }
        public static func corpsDoublon(_ d: Doublon, signature: String) -> String {
            [Bilan.bonjourMail, t("Le \(d.jour.complet), vous avez pris deux fois \(d.montant.complet) sur notre compte. Pouvez-vous nous rembourser le deuxième paiement ?"), signature].joined(separator: "\n\n")
        }

        // Votre mois
        public static func leMois(_ mois: Int) -> String { t("Votre mois \(Factures.de(mois))") }
        public static let surCent = t("Sur 100 € de ventes")
        public static func comparaison(_ autres: String) -> String { t("Le trait montre \(autres).") }
        public static let hausses = t("Ce qui a augmenté")
        public static func pourcent(_ n: Int) -> String { t("+ \(n) %") }
        public static func pasEncore(_ mois: Int) -> String { t("\(Jour.nom(duMois: mois).majuscule) arrive quand tous ses papiers sont là.") }
        public static func partLue(_ p: Part) -> String { t("\(p.nom), \(p.vous) €, et \(p.autres) € chez les autres") }

        // Faire une facture
        public static let faireFacture = "Faire une facture"
        public static let nouvelleFacture = "Nouvelle facture"
        public static let client = "Client"
        public static let nouveauClient = "Nouveau"
        public static func autresClients(_ n: Int) -> String { t("Voir les \(n) autres") }
        public static let nomDuClient = "Son nom"
        public static let mailDuClient = t("Son adresse mail, si vous l’avez")
        public static let mailIncomplet = t("Cette adresse n’est pas complète.")
        public static let objetFacture = "Ce que vous avez vendu"
        public static let montantTTC = t("Montant à payer, TVA comprise")
        public static let tauxTVA = "TVA"
        public static func taux(_ n: Int) -> String { t((n % 10 == 0 ? "\(n / 10)" : "\(n / 10),\(n % 10)") + " %") }
        public static func dontTVA(_ m: Montant) -> String { t("dont \(m.complet) de TVA") }
        public static let aPayerAvant = "À payer avant le"
        public static let voirFacture = "Voir la facture"
        /// L'application ne fait pas la facture : elle la demande.
        public static func demanderFacture(_ c: String) -> String { t("La demander à \(c)") }
        public static let demandees = "Vos factures demandées"
        public static func etat(_ f: FactureDemandee, _ c: String) -> String {
            switch f.etat {
            case .demandee: t("\(f.objet). Demandée le \(f.le.long), \(c) la prépare")
            case .faite: t("\(f.objet). \(c) l’a faite")
            }
        }
        public static let modifier = "Modifier"
        public static let horsTaxe = "Hors taxe"
        public static let totalAPayer = "Total à payer"

        // Payé avec votre argent
        public static let avance = "J’ai avancé"
        public static let titreAvances = "Payé avec votre argent"
        public static func vousDoit(_ m: Montant) -> String { t("La société vous doit \(m.complet)") }
        public static let rienDu = t("La société ne vous doit rien")
        public static let meRembourser = "Me rembourser"
        public static let rembourse = "Remboursé"
        public static let unTicket = "Un ticket"
        public static let unTrajet = "Un trajet"
        public static let nomTicket = "Où vous l’avez payé"
        public static let montant = "Montant"
        public static let ajouter = "Ajouter"
        public static func trajets(_ n: Int) -> String { Textes.nombre(n, "aller-retour", "allers-retours") }
        public static func kilometres(_ n: Int) -> String { t("\(n) km") }
        /// Le cabinet corrige si la voiture est plus grosse, ou plus petite.
        public static let bareme = t("Barème des impôts, voiture de 5 CV")
        public static let vosKilometres = t("Kilomètres, aller et retour")
        public static let trajetNom = "Trajets pour la société"
        public static func leAujourdhui(_ j: Jour) -> String { t("Le \(j.long)") }
        public static let photoTicket = "Photo du ticket"
        public static let trajetDeMoins = "Un trajet de moins"
        public static let trajetDePlus = "Un trajet de plus"
        public static func pour(_ client: String) -> String { t("Facture pour \(client)") }
    }

    public enum Equipe {
        public static let rubrique = "Équipe"
        public static func heuresDuMois(_ mois: Int) -> String { t("Les heures \(Factures.de(mois))") }
        /// 15167 : « 151,67 h »
        public static func heures(_ centiemes: Int) -> String {
            let reste = centiemes % 100
            return t("\(centiemes / 100)\(reste == 0 ? "" : "," + (reste < 10 ? "0" : "") + "\(reste)") h")
        }
        public static let habitude = "Comme d’habitude"
        public static func ecart(_ n: Int) -> String { t(n > 0 ? "\(n) h en plus" : "\(-n) h en moins") }
        public static func absence(_ g: Absence.Genre) -> String {
            switch g {
            case .conge: "Congé"
            case .arret: "Arrêt maladie"
            case .autre: "Autre absence"
            }
        }
        /// « Congé du 8 au 12 février »
        public static func absence(_ a: Absence) -> String {
            let quand = a.du == a.au ? "le \(a.du.long)" : a.du.memeMois(a.au) ? "du \(a.du.numero) au \(a.au.long)" : "du \(a.du.long) au \(a.au.long)"
            return t("\(absence(a.genre)) \(quand)")
        }
        public static let envoyer = "Envoyer les heures"
        public static func envoyees(_ quand: String) -> String { t("Envoyées \(quand)") }
        public static let embaucher = "Embaucher"
        public static func bulletins(_ mois: Int) -> String { t("Bulletins \(Factures.de(mois))") }
        public static func bulletin(_ mois: Int) -> String { t("Bulletin \(Factures.de(mois))") }
        public static func prets(_ n: Int) -> String { t(n > 1 ? "\(n) bulletins, prêts à envoyer" : "1 bulletin, prêt à envoyer") }
        public static let arrivees = "Bientôt dans l’équipe"
        public static func arrive(_ e: Embauche) -> String { t("\(contrat(e.contrat)), à partir du \(e.debut.jour.long)") }

        // Une personne
        public static let heuresEnPlus = t("Heures en plus ou en moins")
        public static let moins = "Une heure de moins"
        public static let plus = "Une heure de plus"
        public static let conges = "Congés qui lui restent"
        public static func jours(_ n: Int) -> String { Textes.nombre(n, "jour", "jours") }
        public static let noter = "Noter une absence"
        public static let du = "Du"
        public static let au = "Au"
        public static let enregistrer = "Noter"
        public static func decompte(_ n: Int, reste: Int) -> String { t("\(jours(n)) de congé, il en restera \(reste)") }
        public static func court(_ g: Absence.Genre) -> String {
            switch g {
            case .conge: "Congé"
            case .arret: "Arrêt"
            case .autre: "Autre"
            }
        }
        public static func retirer(_ a: Absence) -> String { t("Retirer : \(absence(a))") }
        public static let heuresCourt = "Heures"

        // Embaucher
        public static let nouvelle = "Embaucher quelqu’un"
        public static let nom = "Son nom et son prénom"
        public static let poste = "Son travail"
        public static func contrat(_ c: Embauche.Contrat) -> String {
            switch c {
            case .cdi: "CDI"
            case .cdd: "CDD"
            case .extra: "Extra"
            }
        }
        public static let premierJour = "Premier jour, et à quelle heure"
        public static let net = "Salaire net par mois"
        public static func envoyerA(_ c: String) -> String { t("Envoyer à \(c)") }
        public static func avantDeCommencer(_ c: String) -> String { t("Je prépare la déclaration et le contrat. \(c) les valide avant son premier jour.") }
    }

    public enum Demandes {
        public static let qui = t("Qui vous demande un papier ?")
        public static func nom(_ q: Lot.Qui) -> String {
            switch q {
            case .banque: "Ma banque"
            case .client: "Un client"
            case .proprietaire: "Propriétaire"
            case .salarie: "Un salarié"
            }
        }
        /// Sous une tuile : « 6 papiers sur 8 »
        public static func court(_ n: Int, sur: Int) -> String { t(n == sur ? "\(Textes.papiers(n)), tout est prêt" : "\(Textes.nombre(n, "papier prêt", "papiers prêts")) sur \(sur)") }
        public static func termine(_ c: String) -> String { t("\(c) le termine") }
        public static let photo = "Photo"
        public static let demander = "Demander"
        public static func phrase(_ piece: String) -> String { t("Pouvez-vous m’envoyer ce papier : \(piece) ?") }
        public static let demande = "Demandé"
        public static func envoyer(_ n: Int) -> String { t(n > 1 ? "Envoyer les \(n) papiers" : "Envoyer le papier") }
        public static let photoCourrier = "Photographier un courrier"
    }

    public enum Signature {
        public static let aSigner = t("À lire en entier, puis à signer")
        public static func signee(_ quand: String) -> String { t("Signée \(quand)") }
        public static func de(_ cabinet: String) -> String { t("Envoyée par \(Textes.entier(cabinet))") }
        public static let signer = "Signer"
        public static let suite = "Lire la suite"
        public static func vues(_ n: Int, sur total: Int) -> String { t("\(n) page\(n > 1 ? "s" : "") lue\(n > 1 ? "s" : "") sur \(total)") }
        public static let fermee = t("Votre connexion a peut-être coupé. Rien n’est perdu.")
        public static let titre = "Signez dans le cadre"
        public static let recommencer = "Recommencer"
        public static let accord = t("En signant, vous acceptez ce document. Vous le retrouvez ensuite dans Documents.")
        public static let cadre = "Le cadre où signer"
        public static let gardee = t("L’original signé et sa preuve sont gardés. Vous le retrouvez dans vos documents.")
    }
}
