import Noyau

/// Ce qui est écrit sur une carte, petite ou grande, et sur ses deux réponses.
struct MotsDeCarte {
    var titre: String
    /// Sous le titre de la petite carte.
    var mini: String
    /// Sous celui de la grande.
    var sous: String
    /// En très grand, quand il n'y a qu'un paiement.
    var montant: String?
    /// Un paiement chacun, quand il y en a plusieurs.
    var paiements: [Paiement] = []
    /// Le bouton de la petite carte. Foncé, il ouvre ce qu'il faut. Gris, il dit non.
    var bouton: String
    var ouvre = true
    var non = Textes.Accueil.plusTard
    var oui: String

    init(_ c: AFaire, _ espace: Espace) {
        typealias T = Textes.Accueil
        switch c.quoi {
        case .papiers(let f): self.init(f, peutDireNon: espace.peutDireNon(c), mois: espace.mois?.mois ?? espace.aujourdhui.mois, collaborateur: espace.collaborateur)
        case .question(let q): self.init(titre: q.texte, mini: q.court, sous: "", bouton: T.repondre, oui: T.repondre)
        case .lettre(let s): self.init(titre: s.nom, mini: Textes.Signature.aSigner, sous: Textes.Signature.aSigner, bouton: T.lire, oui: T.lire)
        case .heures(let mois):
            let sous = T.heuresSous(espace.equipe?.salaries.count ?? 1)
            self.init(titre: T.heures(mois), mini: sous, sous: sous, bouton: T.repondre, non: T.unChangement, oui: T.commeDHabitude)
        case .annee(let annee):
            let sous = T.bilan(espace.bilan?.aFaire.count ?? 1)
            self.init(titre: Textes.Bilan.titre(annee), mini: sous, sous: sous, bouton: T.voir, oui: T.voir)
        }
    }

    private init(titre: String, mini: String, sous: String, bouton: String, non: String = Textes.Accueil.plusTard, oui: String) {
        self.titre = titre
        self.mini = mini
        self.sous = sous
        self.bouton = bouton
        self.non = non
        self.oui = oui
    }

    private init(_ f: Fournisseur, peutDireNon: Bool, mois: Int, collaborateur: String) {
        typealias T = Textes.Accueil
        let n = f.paiements.count, p = f.paiements.first, jour = p?.jour
        let refus = peutDireNon ? T.jeNeLaiPas(n) : T.plusTard
        switch f.nature {
        case .releve, .ticketZ:
            // Plusieurs mois de retard : « 2 relevés de banque », « Banque des Lilas, novembre et décembre ».
            let titre = n > 1 ? Textes.Factures.genre(f) : Textes.Envoi.duMois(f.nature, jour?.mois ?? mois)
            let lesquels = n > 1 ? Textes.Factures.resume(f, mois: mois) : nil
            if f.nature == .releve {
                self.init(titre: titre, mini: lesquels ?? T.releve(f.nom), sous: lesquels ?? f.nom, bouton: T.choisir, oui: T.choisirPdf)
            } else {
                let sous = lesquels ?? T.caisse(f.nom, jour)
                self.init(titre: titre, mini: sous, sous: sous, bouton: refus, non: refus, oui: T.jeLai(n))
                ouvre = false
            }
        case .document:
            // Ce que le cabinet en dit : une phrase sur la petite carte, tout sur la grande.
            let mini = Textes.Factures.pourquoi(f, collaborateur), sous = f.mot ?? f.ou
            self.init(titre: f.nom, mini: mini, sous: sous.isEmpty ? mini : sous, bouton: refus, non: refus, oui: T.jeLai(n))
            ouvre = false
        case .facture, .ticket, .devis, .courrier, .ticketCarte:
            let moyens = Set(f.paiements.map(\.moyen)), total = f.paiements.compactMap(\.montant).reduce(.zero, +)
            let combien = T.factures(n, f.nature, nil)
            let mini = n > 1 ? combien : jour?.court ?? combien
            let sous = p.map(Textes.Envoi.paye) ?? ""
            self.init(
                titre: f.nom, mini: total > .zero ? mini + ", " + total.complet : mini,
                sous: n > 1 ? T.factures(n, f.nature, moyens.count == 1 ? p?.moyen : nil) : sous.isEmpty ? combien : sous,
                bouton: refus, non: refus, oui: T.jeLai(n)
            )
            ouvre = false
            if n > 1 { paiements = f.paiements } else { montant = p?.montant.map { $0.centimes % 100 == 0 ? $0.rond : $0.complet } }
        }
        // Le cabinet le redemande : il dit pourquoi.
        if f.nature != .document, let mot = f.mot, !mot.isEmpty {
            self.mini = Textes.Factures.sous(f, mois: mois)
            self.sous += "\n" + mot
        }
    }
}
