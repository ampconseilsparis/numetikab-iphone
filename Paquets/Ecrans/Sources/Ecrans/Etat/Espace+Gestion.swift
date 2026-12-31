import Foundation
import Noyau
import SwiftUI

/// La facture que le client est en train de faire. Elle reste là s'il va voir ailleurs.
struct BrouillonFacture: Hashable {
    var id = UUID().uuidString.lowercased()
    var client: Client.ID?
    var nouveau = false
    var nom = ""
    var mail = ""
    var objet = ""
    var montant: Montant?
    /// Vide tant qu'il n'en a pas choisi un lui-même.
    var taux: Int?
    var avant: Jour?
}

/// La personne qu'il s'apprête à embaucher.
struct BrouillonEmbauche: Hashable {
    var id = UUID().uuidString.lowercased()
    var nom = ""
    var poste = ""
    var contrat = Embauche.Contrat.cdi
    var debut: Moment?
    var net = 1600
}

/// Un ticket payé avec son argent, pas encore ajouté.
struct BrouillonAvance: Hashable {
    var nom = ""
    var montant: Montant?
    var trajets = 1
    /// Ce qu'il écrit, quand le cabinet ne connaît pas la distance.
    var kilometres = ""
}

// L'argent, l'équipe, ce qu'on lui demande et ce qu'il signe.
extension Espace {
    var argent: Argent? { gestion?.argent }
    var equipe: Equipe? { gestion?.equipe }
    var aSigner: [ASigner] { gestion?.signatures.filter { $0.signeLe == nil } ?? [] }

    func salarie(_ id: Salarie.ID) -> Salarie? { equipe?.salaries.first { $0.id == id } }
    func lot(_ id: Lot.ID) -> Lot? { gestion?.lots.first { $0.id == id } }
    func signature(_ id: ASigner.ID) -> ASigner? { gestion?.signatures.first { $0.id == id } }

    /// Pose une question au cabinet, depuis n'importe quel écran.
    func poser(_ texte: String) {
        withAnimation(mouvement(.glisse)) { onglet = .questions }
        Task { await demander(texte) }
    }

    // MARK: L'argent

    func envisager(_ g: Idee.Genre) {
        if idee.genre != g { idee = Idee(g) }
        if page != .etSi { ouvrir(.etSi) }
    }

    /// Un mail tout prêt, qu'il envoie lui-même depuis sa boîte.
    func relancer(_ c: Creance) async {
        let connue = argent?.clients.first { $0.nom == c.client }?.mail
        let mail = Courriel(a: c.mail ?? connue ?? c.client, objet: Textes.Argent.objetRelance(c), corps: Textes.Argent.corpsRelance(c, aujourdhui: aujourdhui, signature: signature))
        guard await services.ecrire(mail) else { return }
        repondre(.relance(creance: c.id))
        reussites += 1
        dire(Paroles.relance(c.client))
    }

    func repondre(doublon d: Doublon, _ suite: Doublon.Suite) async {
        if suite == .reclame {
            let mail = Courriel(a: "", objet: Textes.Argent.objetDoublon(d), corps: Textes.Argent.corpsDoublon(d, signature: signature))
            guard await services.ecrire(mail) else { return }
            dire(Paroles.reclame)
        }
        withAnimation(mouvement(.glisse)) { repondre(.doublon(id: d.id, suite: suite)) }
    }

    /// Sans client connu, il écrit le premier.
    var clientNouveau: Bool { facture.nouveau || argent?.clients.isEmpty != false }

    private var clientConnu: Client? { clientNouveau ? nil : argent?.clients.first { $0.nom == facture.client } }
    /// La comptabilité ne connaît pas toujours l'adresse d'un client : il peut la donner, une seule fois.
    var clientSansMail: Bool { clientConnu.map { $0.mail == nil } ?? false }
    /// Ce qu'il a tapé ne peut pas être une adresse. Vide, elle l'est : le cabinet la demandera.
    var mailIncomplet: Bool { (clientNouveau || clientSansMail) && !facture.mail.allSatisfy(\.isWhitespace) && !Self.estAdresse(facture.mail) }

    /// Celui qu'il a choisi, sinon celui que propose le cabinet. Sans rien savoir, le taux normal.
    var tauxFacture: Int {
        get { facture.taux ?? argent?.taux.flatMap { FactureFaite.lesTaux.contains($0) ? $0 : nil } ?? 200 }
        set { facture.taux = newValue }
    }

    /// La facture, dès qu'elle est complète.
    var facturePrete: FactureFaite? {
        let b = facture
        let propre = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines) }
        let mail = propre(b.mail), dite = mail.isEmpty ? nil : mail
        let qui = clientNouveau ? Client(nom: propre(b.nom), mail: dite) : clientConnu.map { Client(nom: $0.nom, mail: $0.mail ?? dite) }
        guard let qui, !qui.nom.isEmpty, !mailIncomplet, !propre(b.objet).isEmpty, let m = b.montant, m > .zero else { return nil }
        return FactureFaite(id: b.id, client: qui, objet: propre(b.objet), montant: m, taux: tauxFacture, avant: b.avant ?? aujourdhui.plus(30))
    }

    func envoyerFacture() {
        guard let f = facturePrete else { return }
        repondre(.facture(f))
        facture = BrouillonFacture()
        reussites += 1
        eteindre()
        if page == .facture { revenir() }
        dire(Paroles.factureDemandee(collaborateur), pendant: 3.4)
    }

    func ajouterTicket() {
        let nom = avance.nom.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nom.isEmpty, let m = avance.montant, m > .zero else { return }
        withAnimation(mouvement(.glisse)) {
            repondre(.avance(Avance(id: UUID().uuidString.lowercased(), nom: nom, sous: Textes.Argent.leAujourdhui(aujourdhui), montant: m)))
            avance.nom = ""
            avance.montant = nil
        }
        reussites += 1
    }

    /// Ce qu'il a roulé : ses allers et retours si on connaît la distance, sinon ce qu'il écrit.
    var kilometres: Int? {
        if let trajet = argent?.trajet { return trajet * avance.trajets }
        return Int(avance.kilometres.filter { !$0.isWhitespace }).flatMap { (1...5_000).contains($0) ? $0 : nil }
    }

    func ajouterTrajets() {
        guard let a = argent, let km = kilometres else { return }
        let sous = a.trajet == nil ? Textes.Argent.kilometres(km) : Textes.Argent.trajets(avance.trajets)
        withAnimation(mouvement(.glisse)) {
            repondre(.avance(Avance(id: UUID().uuidString.lowercased(), nom: Textes.Argent.trajetNom, sous: sous, montant: a.indemnite(km), kilometres: km)))
            avance.trajets = 1
            avance.kilometres = ""
        }
        reussites += 1
    }

    func seRembourser() {
        guard let a = argent, !a.dues.isEmpty else { return }
        withAnimation(mouvement(.glisse)) { repondre(.rembourse(avances: a.dues.map(\.id))) }
        reussites += 1
        dire(Paroles.rembourse, pendant: 3.4)
    }

    // MARK: L'équipe

    func envoyerHeures() {
        withAnimation(mouvement(.glisse)) { repondre(.envoieHeures) }
        reussites += 1
        dire(Paroles.heuresParties)
    }

    /// Une absence qui commence après sa fin n'existe pas : `Absence` remet les deux jours dans l'ordre.
    func noter(_ a: Absence, pour s: Salarie) {
        withAnimation(mouvement(.glisse)) { repondre(.absence(salarie: s.id, a)) }
        reussites += 1
    }

    var embauchePrete: Embauche? {
        let nom = embauche.nom.trimmingCharacters(in: .whitespacesAndNewlines), poste = embauche.poste.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nom.isEmpty, !poste.isEmpty else { return nil }
        return Embauche(id: embauche.id, nom: nom, poste: poste, contrat: embauche.contrat, debut: debutEmbauche, net: Montant(euros: embauche.net))
    }

    /// Le lundi qui suit, à 10 h, tant qu'il n'a rien choisi.
    var debutEmbauche: Moment {
        embauche.debut ?? Moment(jour: aujourdhui.plus(8 - aujourdhui.jourDeSemaine), heure: 10, minute: 0)
    }

    func envoyerEmbauche() {
        guard let e = embauchePrete else { return }
        repondre(.embauche(e))
        embauche = BrouillonEmbauche()
        reussites += 1
        revenir()
        dire(Paroles.embaucheEnvoyee(collaborateur), pendant: 3.4)
    }

    // MARK: Signer

    /// Assez de traits pour être une signature, pas un doigt posé par erreur.
    var signatureTracee: Bool { trace.reduce(0) { $0 + $1.count } > 12 }

    /// Le document entier, demandé au cabinet la première fois qu'il l'ouvre.
    func ouvrir(lettre id: ASigner.ID) async {
        guard lettres[id]?.fichier == nil else { return }
        lettres[id, default: Lettre()].ratee = false
        let de = societe?.id, fichier = try? await source.contenu(id)
        guard societe?.id == de, !Task.isCancelled else { return }
        lettres[id, default: Lettre()].fichier = fichier
        lettres[id, default: Lettre()].vues.formUnion((signature(id)?.pagesVues ?? []).map { $0 - 1 })
        lettres[id, default: Lettre()].ratee = fichier == nil
    }

    func vues(_ pages: Set<Int>, de total: Int, lettre id: ASigner.ID) {
        guard var l = lettres[id] else { return }
        l.pages = total
        l.vues.formUnion(pages)
        guard l != lettres[id] else { return }
        withAnimation(mouvement(.bref)) { lettres[id] = l }
        // La preuve se fait au fil de la lecture. Sans réseau, elle repart au moment de signer.
        Task { _ = try? await source.lues(id, l.vues) }
    }

    /// Il a tout vu : la page du service de signature s'ouvre, ou le cadre où signer avec le doigt.
    func allerSigner(_ s: ASigner) async {
        guard let lettre = lettres[s.id], lettre.lue, !occupe else { return }
        occupe = true
        defer { occupe = false }
        do {
            guard try await source.lues(s.id, lettre.vues) else { return dire(Paroles.pasTout) }
            if let page = try await source.pageOuSigner(s.id) {
                await services.ouvrir(page)
                // Signée ou non, c'est le cabinet qui le sait. Le document signé remplace l'autre.
                await charger()
                if signature(s.id)?.signeLe != nil {
                    lettres[s.id] = nil
                    reussites += 1
                    await ouvrir(lettre: s.id)
                }
            } else {
                withAnimation(mouvement(.glisse)) { signe = true }
            }
        } catch {
            dire(Paroles.pasParti)
        }
    }

    /// Jamais sans avoir vu toutes les pages.
    func signer(_ s: ASigner) {
        guard let lettre = lettres[s.id], lettre.lue, signatureTracee, let dessin = try? JSONEncoder().encode(trace) else { return }
        withAnimation(mouvement(.glisse)) {
            repondre(.signe(document: s.id, trace: dessin, pages: lettre.pages))
            signe = false
            trace = []
        }
        reussites += 1
    }
}
