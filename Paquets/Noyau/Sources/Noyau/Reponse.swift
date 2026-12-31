import Foundation

/// Ce que le client répond. Gardé sur l'iPhone, puis envoyé au cabinet dans l'ordre où il l'a dit.
/// Une réponse devenue inutile, parce que le papier est arrivé entre-temps, est acceptée sans effet.
public struct Reponse: Codable, Hashable, Sendable {
    public enum Quoi: Codable, Hashable, Sendable {
        /// « Je ne l'ai pas », et pourquoi.
        case explique(paiement: Paiement.ID, motif: Motif)
        /// « Changer » : il reprend sa réponse.
        case reprend(paiement: Paiement.ID)
        case question(id: Question.ID, choix: String?)
        case confie(proposition: Proposition.ID, oui: Bool)
        /// Un geste de l'année : le mail est parti, le client continue sans, ou il se ravise.
        case geste(id: Geste.ID, etat: Geste.Suite)
        /// Au dernier jour de l'exercice. Vide : on garde celui de l'an dernier, et le cabinet le vérifie.
        case chiffres(annee: Int?, stock: Montant?, caisse: Montant?)
        case sansPetits(annee: Int?)
        /// Un papier demandé au cabinet, avec sa phrase toute faite. Il part dans la conversation. `id` : deux fois la même demande n'en font qu'une.
        case message(id: Message.ID, texte: String)
        case rappel(quand: Rappel)
        // L'argent
        case doublon(id: Doublon.ID, suite: Doublon.Suite)
        case relance(creance: Creance.ID)
        case facture(FactureFaite)
        case avance(Avance)
        case rembourse(avances: [Avance.ID])
        // L'équipe
        case heures(salarie: Salarie.ID, ecart: Int)
        case absence(salarie: Salarie.ID, Absence)
        case sansAbsence(salarie: Salarie.ID, Absence)
        case envoieHeures
        case embauche(Embauche)
        /// Le dessin de sa signature. Le service de signature du cabinet l'appose, et garde la preuve.
        /// `pages` : toutes celles du document, vues avant de signer. Le cabinet refuse une signature qui n'en a pas lu assez.
        case signe(document: ASigner.ID, trace: Data, pages: Int)
    }

    public var societe: Societe.ID?
    public var quoi: Quoi
    public var le: Moment

    public init(societe: Societe.ID?, quoi: Quoi, le: Moment) {
        self.societe = societe
        self.quoi = quoi
        self.le = le
    }
}

// La même liste se tient à jour de la même façon sur l'iPhone et chez le cabinet.
extension Manque {
    /// Une réponse du client. Un papier déjà reçu l'emporte toujours.
    public mutating func appliquer(_ r: Reponse) {
        switch r.quoi {
        case .explique(let p, let motif):
            if !aRecu(p) { noter(.explique(motif), pour: p) }
        case .reprend(let p):
            if !aRecu(p) { noter(nil, pour: p) }
        case .question(let id, let choix):
            if mois?.question?.id == id { mois?.question?.reponse = choix }
        case .confie(let p, let oui):
            mois?.confier(p, oui)
        case .geste(let id, let suite):
            bilan?.suivre(suite, pour: id, a: r.le)
        case .chiffres(let annee, let stock, let caisse):
            guard deCetteAnnee(annee), let g = bilan?.gestes.first(where: { $0.genre == .chiffres }) else { return }
            bilan?.noter(stock == nil || caisse == nil ? .force : .recu, pour: g.id)
        case .sansPetits(let annee):
            if deCetteAnnee(annee) { bilan?.petits = nil }
        case .message, .rappel, .doublon, .relance, .facture, .avance, .rembourse, .heures, .absence, .sansAbsence, .envoieHeures, .embauche, .signe:
            break
        }
    }

    /// Un envoi arrivé : sa ligne, ou son geste, avance.
    public mutating func recevoir(_ recu: Recu, _ depot: Depot) {
        switch recu {
        case .courrier:
            break
        case .fichier(let lu):
            guard let g = depot.geste else { return }
            if lu.lues == 0 { bilan?.ranger(g) } else { bilan?.ajouter(lu.nouvelles, pour: g) }
        case .papier(let papier):
            // Le ticket de carte prouve le paiement, pas l'achat : on continue sans facture.
            let ticket = depot.lecture.nature == .ticketCarte
            if let p = depot.paiement, !ticket || !aRecu(p) { noter(ticket ? .explique(.sansFacture) : .recu(papier: papier.id), pour: p) }
            if let g = depot.geste, !deSaListe(depot.paiement, g) {
                let rang = bilan?.rang(papier.jour)
                bilan?.ajouter(pour: g, rang: rang, papier: papier.id, ticket ? .force : .recu)
            }
        }
    }

    /// Un envoi encore sur l'iPhone : le client n'a plus rien à faire, mais rien n'est reçu.
    public mutating func attendre(_ envoi: Envoi.ID, _ depot: Depot) {
        if let p = depot.paiement, !aRecu(p) { noter(.attend(envoi: envoi), pour: p) }
        if let g = depot.geste, !deSaListe(depot.paiement, g) { bilan?.retenir(depot.genre == .annee ? nil : 1, pour: g, envoi: envoi) }
    }

    /// Ce paiement avance, ou revient dans la liste : celui du mois demandé, ou un plus ancien.
    public mutating func noter(_ etat: EtatPaiement?, pour paiement: Paiement.ID) {
        mois?.noter(etat, pour: paiement)
        bilan?.marquer(etat, paiement: paiement)
    }

    /// Une réponse gardée longtemps ne touche pas à l'exercice suivant.
    private func deCetteAnnee(_ annee: Int?) -> Bool { annee == nil || annee == bilan?.annee }

    /// Tout ce dont on a la liste : le mois demandé, puis le reste de l'année. Un paiement n'est que dans l'un des deux.
    public var dus: [Fournisseur] { (mois?.fournisseurs ?? []) + (bilan?.fournisseurs ?? []) }

    private func aRecu(_ paiement: Paiement.ID) -> Bool { dus.contains { $0.paiements.contains { $0.id == paiement && $0.estRecu } } }

    /// Ce paiement a déjà fait avancer ce geste : il ne se compte pas une deuxième fois.
    private func deSaListe(_ paiement: Paiement.ID?, _ geste: Geste.ID) -> Bool {
        guard let paiement else { return false }
        return bilan?.gestes.first { $0.id == geste }?.paiements?.contains { $0.id == paiement } ?? false
    }
}
