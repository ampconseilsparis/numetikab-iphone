import Foundation

/// Un message qui arrive quand l'application est fermée. Jamais un nom ni un montant : l'écran verrouillé se lit par-dessus l'épaule.
public struct Avis: Codable, Hashable, Sendable {
    public enum Sorte: String, Codable, Hashable, Sendable, CaseIterable {
        /// Le rappel que le client a choisi, avec ce qui manque.
        case manque
        /// Le même rappel quand un mois vient de finir : il demande le relevé de banque, et le ticket Z de la caisse.
        case mois
        case reponse, question
        /// Une de ses photos ne se lit pas.
        case reprendre
        /// La veille du prélèvement. Le montant reste dans l'application.
        case tva
    }

    public var sorte: Sorte
    public var societe: Societe.ID?
    /// Le paiement dont il parle : l'application ouvre sa ligne.
    public var paiement: Paiement.ID?

    public init(_ sorte: Sorte, societe: Societe.ID? = nil, paiement: Paiement.ID? = nil) {
        self.sorte = sorte
        self.societe = societe
        self.paiement = paiement
    }
}

/// Où le cabinet écrit à cet iPhone. C'est Apple qui la donne, et elle change parfois.
public struct AdresseIphone: Codable, Hashable, Sendable {
    public var jeton: String
    /// Apple a une autre porte pour une application à l'essai.
    public var essai: Bool

    public init(jeton: String, essai: Bool) {
        self.jeton = jeton
        self.essai = essai
    }
}

// MARK: Le mois à demander

/// Ce que le client a tous les mois, et le jour où l'application commence à le demander.
public struct Demande: Hashable, Sendable {
    public var le: Jour
    public var releves: Int
    public var caisses: Int

    /// Le mois qui vient de finir.
    public var mois: Int { (le.mois + 10) % 12 + 1 }

    public init(le: Jour, releves: Int, caisses: Int) {
        self.le = le
        self.releves = releves
        self.caisses = caisses
    }
}

extension MoisEnCours {
    /// Vide pour qui n'a ni banque ni caisse à suivre.
    public var demande: Demande? {
        guard let prochaineDemande else { return nil }
        let combien = { (n: Nature) in fournisseurs.count { $0.nature == n } }
        let d = Demande(le: prochaineDemande, releves: prochainsReleves ?? combien(.releve), caisses: prochainesCaisses ?? combien(.ticketZ))
        return d.releves + d.caisses == 0 ? nil : d
    }
}

// MARK: Les rappels

extension Rappel {
    /// Le prochain, après ce moment.
    public func prochain(apres m: Moment) -> Moment? {
        guard let heure else { return nil }
        var jour = m.jour
        // Un mois et un jour : on y croise toujours un 5.
        for _ in 0...31 {
            let quand = Moment(jour: jour, heure: heure, minute: 0)
            if tombe(jour), quand > m { return quand }
            jour = jour.lendemain
        }
        return nil
    }

    private func tombe(_ j: Jour) -> Bool {
        switch self {
        case .lundi: j.jourDeSemaine == 1
        case .dimanche: j.jourDeSemaine == 7
        case .mensuel: j.jour == 5
        case .jamais: false
        }
    }
}

/// Les rappels que l'iPhone garde lui-même tant que le cabinet ne peut pas lui écrire. Le cabinet suit les mêmes règles.
public struct Programme: Hashable, Sendable {
    public var rappel: Rappel
    public var manquent: Int
    public var demande: Demande?
    /// Le jour où sa TVA part, quand il y en a une à payer.
    public var tva: Jour?
    public var societe: Societe.ID?
    /// Le cabinet écrit à cet iPhone : il ne garde plus que la pastille sur l'icône.
    public var cabinet: Bool

    public init(rappel: Rappel, manquent: Int, demande: Demande? = nil, tva: Jour? = nil, societe: Societe.ID? = nil, cabinet: Bool = false) {
        self.rappel = rappel
        self.manquent = manquent
        self.demande = demande
        self.tva = tva
        self.societe = societe
        self.cabinet = cabinet
    }

    public struct Prevu: Hashable, Sendable {
        public var avis: Avis
        public var titre: String
        public var texte: String
        public var quand: Moment
    }

    /// Le nombre sur l'icône. Rien pour qui ne veut aucun rappel.
    public var pastille: Int { rappel == .jamais ? 0 : manquent }

    /// Le prochain rappel, et le premier à partir du jour de la demande : celui-là parle du mois qui vient de finir.
    /// La demande ne fait donc jamais un message de plus. La veille de la TVA, au matin, passe devant un rappel du même jour.
    public func prevus(apres maintenant: Moment) -> [Prevu] {
        guard !cabinet, rappel != .jamais else { return [] }
        let duMois = demande.flatMap { rappel.prochain(apres: max(maintenant, Moment(jour: $0.le, heure: 0, minute: 0))) }
        let veille = tva.map { Moment(jour: $0.veille, heure: 10, minute: 0) }.flatMap { $0 > maintenant ? $0 : nil }
        var l: [Prevu] = []
        if manquent > 0, let quand = rappel.prochain(apres: maintenant), quand != duMois, quand.jour != veille?.jour { l.append(prevu(.manque, quand)) }
        if let duMois, duMois.jour != veille?.jour { l.append(prevu(.mois, duMois)) }
        if let veille { l.append(prevu(.tva, veille)) }
        return l
    }

    /// « Me le redire demain » : la promesse tient tant qu'il manque quelque chose, avec le nombre du moment.
    /// Si un autre rappel tombe ce jour-là, il suffit.
    public func redit(_ promis: Moment?, apres maintenant: Moment) -> Prevu? {
        guard let promis, promis > maintenant, pastille > 0, !prevus(apres: maintenant).contains(where: { $0.quand.jour == promis.jour }) else { return nil }
        return prevu(.manque, promis)
    }

    private func prevu(_ s: Avis.Sorte, _ quand: Moment) -> Prevu {
        let dit = Textes.Notification.ecrire(s, manquent: manquent, demande)
        return Prevu(avis: Avis(s, societe: societe), titre: dit.titre, texte: dit.sous, quand: quand)
    }
}

extension Moment {
    /// L'heure qu'il est, à Paris.
    public static var maintenant: Moment {
        var calendrier = Calendar(identifier: .gregorian)
        calendrier.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        let c = calendrier.dateComponents([.year, .month, .day, .hour, .minute], from: .now)
        let jour = Jour(annee: c.year ?? 2027, mois: c.month ?? 1, jour: c.day ?? 1) ?? Jour(annee: 2027, mois: 1, jour: 1)!
        return Moment(jour: jour, heure: c.hour ?? 0, minute: c.minute ?? 0)
    }
}
