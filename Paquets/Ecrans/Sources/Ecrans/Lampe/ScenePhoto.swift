import Noyau
import SwiftUI

/// Prendre un papier en photo, puis voir ce que le robot en a compris.
struct ScenePhoto: View {
    let espace: Espace
    private static let bas: CGFloat = 126

    var body: some View {
        ZStack(alignment: .bottom) {
            if espace.prise.etape != .coupe {
                espace.appareil.image(espace.sujet, lumiere, bas: lumiere.prise || espace.quitter != nil ? 0 : Self.bas)
                    .accessibilityLabel(lumiere.prise ? "" : Textes.Voix.viseur)
            }
            Group {
                switch espace.prise.etape {
                case .vise, .net, .lit: if espace.quitter == nil { commandes }
                case .lus(let ids): PanneauLus(espace: espace, papiers: ids.compactMap(espace.papier))
                case .carte(let l, let force): PanneauTicketCarte(espace: espace, lecture: l, force: force)
                case .doute(let l, let choix): PanneauDoute(espace: espace, lecture: l, choix: choix)
                case .inconnu(let l): PanneauInconnu(espace: espace, lecture: l)
                case .autreMois(let l, let p): PanneauPasLeBon(espace: espace, lecture: l, paiement: p)
                case .partiel(let l, let p): PanneauPasLeBon(espace: espace, lecture: l, paiement: p, partiel: true)
                case .bonne(let l): PanneauBonne(espace: espace, lecture: l)
                case .garde(let n): PanneauGarde(espace: espace, combien: n)
                case .deja: PanneauDeja(espace: espace)
                case .refus(let r): PanneauRefus(espace: espace, refus: r)
                case .coupe: PanneauCoupe(espace: espace)
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private var lumiere: Lumiere {
        switch espace.prise.etape {
        case .vise, .net, .lit: espace.prise.vus > 0 ? .net : .vise
        case .refus: .refus
        default: .lu
        }
    }

    // MARK: Le déclencheur

    private var commandes: some View {
        ZStack {
            Button { Task { await espace.declencher() } } label: {
                Text(Textes.Envoi.prendre).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(Color.encre)
                    .frame(width: 66, height: 66)
                    .background(.white, in: .circle)
                    .padding(4.5)
                    .overlay { Circle().stroke(espace.prise.etape == .vise ? Color.jaune : .menthe, lineWidth: 4.5) }
                    .padding(4.5)
                    .contentShape(.circle)
            }
            .buttonStyle(BoutonRond())
            .disabled(espace.prise.etape == .lit)
            .opacity(espace.prise.etape == .lit ? 0.45 : 1)
            .accessibilityLabel(Textes.Envoi.prendreLong)
            if peutPlusieurs {
                Button(Textes.Envoi.plusieurs) { espace.basculerPlusieurs() }
                    .buttonStyle(BoutonPlusieurs(choisi: espace.prise.plusieurs))
                    .accessibilityAddTraits(espace.prise.plusieurs ? .isSelected : [])
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
        .dynamicTypeSize(...(.xxLarge))
    }

    /// Plusieurs papiers d'un coup, s'il en reste au moins deux.
    private var peutPlusieurs: Bool {
        if case .papier = espace.prise.but, espace.mois == nil { return true }
        // Un ticket Z par soir : il y en a toujours plusieurs.
        return espace.natureVisee == .ticketZ || espace.aPrendreEncore > 1
    }
}

private struct BoutonRond: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.enfonce(configuration.isPressed) }
}

private struct BoutonPlusieurs: ButtonStyle {
    let choisi: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .texte(15, .semibold)
            .foregroundStyle(choisi ? Color.encre : .ciel)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(choisi ? Color.jaune : .voute, in: .capsule)
            .enfonce(configuration.isPressed)
    }
}

// MARK: C'est lu

private struct PanneauLus: View {
    let espace: Espace
    let papiers: [Papier]

    var body: some View {
        PanneauBas {
            if let p = papiers.first {
                if papiers.count == 1 {
                    TitreLu(nom: p.fournisseur, montant: p.montant?.complet, sous: sous(p))
                } else {
                    // Les ventes de la caisse ne s'ajoutent pas aux achats.
                    let achats = papiers.filter { $0.sens == .achat }, comptes = achats.isEmpty ? papiers : achats
                    TitreLu(nom: Textes.Envoi.papiers(papiers.count), montant: total(\.montant, comptes)?.complet, sous: total(\.tva, achats).map(Textes.Envoi.baisse) ?? "")
                }
                Trajet(papiers, aujourdhui: espace.aujourdhui).padding(.top, 12)
            }
            ResteDuLot(espace: espace)
        } boutons: {
            Suite(espace: espace, fin: Textes.Envoi.derniere)
        }
    }

    private func total(_ quoi: KeyPath<Papier, Montant?>, _ lesquels: [Papier]) -> Montant? {
        let sommes = lesquels.compactMap { $0[keyPath: quoi] }
        return sommes.isEmpty ? nil : sommes.reduce(.zero, +)
    }

    private func sous(_ p: Papier) -> String {
        if p.nature.duMois { return Textes.Envoi.periode(p.nature, p.debut, p.jour) }
        return p.sens == .achat ? p.tva.map(Textes.Envoi.baisse) ?? Textes.Envoi.description(p) : Textes.Envoi.description(p)
    }
}

/// Une facture de l'année. S'il en faut plusieurs, on dit où on en est.
private struct PanneauBonne: View {
    let espace: Espace
    let lecture: Lecture

    var body: some View {
        let g = espace.gesteVise.flatMap { $0.suffitDUn ? nil : $0 }, encore = g == nil ? 0 : espace.aPrendreEncore
        let complete = g == nil && lecture.absentes.isEmpty
        PanneauBas {
            VStack(alignment: .leading, spacing: 4) {
                TitrePanneau(g.map { Textes.Bilan.recues($0.recus ?? $0.nombre, sur: $0.nombre) } ?? (complete ? Textes.TicketCarte.complet : Textes.TicketCarte.recu))
                Text(encore > 0 ? Textes.Bilan.encore(encore) : Textes.TicketCarte.suite(lecture.nature)).texte(15, .regular, .encreDouce)
            }
            if complete { Mentions(lecture: lecture).padding(.top, 12) }
            ResteDuLot(espace: espace)
        } boutons: {
            Suite(espace: espace, fin: Textes.continuer)
        }
    }
}

/// Le réseau manque, ou le cabinet ne répond pas : le papier est en sûreté ici, et il partira tout seul.
private struct PanneauGarde: View {
    let espace: Espace
    let combien: Int

    var body: some View {
        PanneauBas {
            HStack(spacing: 13) {
                Pastille(icone: Icone.nuage.rawValue, cote: 44, fond: .ambreClair, encre: .ambreFonce)
                VStack(alignment: .leading, spacing: 3) {
                    TitrePanneau(Textes.Factures.attendReseau(combien))
                    Text(combien > 1 ? Textes.Factures.partiraSeul : Textes.Factures.partiraSeulUn).texte(15, .regular, .encreDouce)
                }
            }
            ResteDuLot(espace: espace, attente: false)
        } boutons: {
            Suite(espace: espace)
        }
    }
}

private struct PanneauDeja: View {
    let espace: Espace

    var body: some View {
        PanneauBas {
            VStack(alignment: .leading, spacing: 4) {
                TitrePanneau(Textes.Envoi.deja)
                Text(Textes.Envoi.dejaSous).texte(15, .regular, .encreDouce)
            }
            ResteDuLot(espace: espace)
        } boutons: {
            Suite(espace: espace)
        }
    }
}

/// Dans un lot, ceux qui sont à reprendre, et ceux qui attendent encore.
private struct ResteDuLot: View {
    let espace: Espace
    var attente = true

    var body: some View {
        let refaire = espace.prise.refaire, attendent = attente ? espace.attendent : 0
        if refaire > 0 { ligne(Textes.Envoi.aRefaire(refaire), .ambreFonce) }
        if attendent > 0 { ligne(Textes.Factures.attendReseau(attendent), .encreDouce) }
    }

    private func ligne(_ texte: String, _ couleur: Color) -> some View {
        Text(texte).texte(15, .medium, couleur).lineSpacing(2).padding(.top, 12)
    }
}

/// « Terminer », avec « Photo suivante » tant qu'il en reste. Depuis une autre application, on y retourne.
private struct Suite: View {
    let espace: Espace
    var fin = Textes.Envoi.terminer

    var body: some View {
        if let quitter = espace.quitter {
            Button(Textes.Envoi.terminer, action: quitter).buttonStyle(BoutonPrincipal())
        } else if espace.aPrendreEncore > 0 {
            CoteACote {
                Button(Textes.Envoi.terminer) { espace.terminerGeste() }.buttonStyle(BoutonSecond())
                Button(espace.enMorceaux != nil && espace.prise.origine == .fichier ? Textes.Envoi.fichierSuivant : Textes.Envoi.suivante) { espace.suivante() }.buttonStyle(BoutonPrincipal())
            }
        } else {
            Button(fin) { espace.terminerGeste() }.buttonStyle(BoutonPrincipal())
        }
    }
}

// MARK: C'est le ticket de carte

private struct PanneauTicketCarte: View {
    let espace: Espace
    let lecture: Lecture
    let force: Bool

    var body: some View {
        PanneauBas(choix: AnyHashable(force)) {
            VStack(alignment: .leading, spacing: 4) {
                TitrePanneau(force ? Textes.TicketCarte.queCa : Textes.TicketCarte.manque(lecture.absentes.count))
                Text(Textes.TicketCarte.pourquoi).texte(15, .regular, .encreDouce)
            }
            .padding(.bottom, 12)
            if force {
                Avertissement(alertes: PasserOutre.sansFacture(lecture.montant, collaborateur: espace.collaborateur))
            } else {
                Mentions(lecture: lecture)
            }
            ResteDuLot(espace: espace, attente: false)
        } boutons: {
            if espace.quitter != nil {
                ailleurs
            } else if force {
                VStack(spacing: 9) {
                    Button(Textes.TicketCarte.double) { Task { await espace.demanderDouble() } }.buttonStyle(BoutonPrincipal())
                    Button(Textes.TicketCarte.jeSais, action: accepter).buttonStyle(BoutonSecond(large: true))
                }
            } else {
                CoteACote {
                    Button(Textes.TicketCarte.double) { Task { await espace.demanderDouble() } }.buttonStyle(BoutonSecond())
                    Button(Textes.TicketCarte.reprendre) { espace.reprendrePhoto() }.buttonStyle(BoutonPrincipal())
                }
                Button(Textes.TicketCarte.jeNaiQueCa) { espace.avertir(lecture) }.buttonStyle(BoutonLien())
            }
        }
    }

    /// Depuis une autre application, il n'y a pas de photo à reprendre : on ferme, ou on l'envoie en le sachant.
    @ViewBuilder private var ailleurs: some View {
        if force {
            VStack(spacing: 9) {
                Button(Textes.fermer) { espace.eteindre() }.buttonStyle(BoutonPrincipal())
                Button(Textes.TicketCarte.jeSais, action: accepter).buttonStyle(BoutonSecond(large: true))
            }
        } else {
            CoteACote {
                Button(Textes.TicketCarte.jeNaiQueCa) { espace.avertir(lecture) }.buttonStyle(BoutonSecond())
                Button(Textes.fermer) { espace.eteindre() }.buttonStyle(BoutonPrincipal())
            }
        }
    }

    private func accepter() { Task { await espace.accepterTicket(lecture) } }
}

/// Les quatre choses sans lesquelles un papier ne vaut pas facture.
private struct Mentions: View {
    let lecture: Lecture

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible())], spacing: 9) {
            ForEach(Lecture.Mention.allCases) { m in
                let la = lecture.contient(m)
                HStack(spacing: 10) {
                    Image(systemName: (la ? Icone.coche : .croix).rawValue).font(.system(size: 14, weight: .bold))
                    Text(Textes.TicketCarte.mention(m)).texte(15, .semibold)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(la ? Color.vertFonce : Color(0x7A4B00))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(la ? Color(0xE8F8F5) : .ambreClair, in: .rect(cornerRadius: 13))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Textes.TicketCarte.presence(m, la: la))
            }
        }
    }
}

// MARK: Un doute

private struct PanneauDoute: View {
    let espace: Espace
    let lecture: Lecture
    let choix: [Paiement.ID]

    var body: some View {
        // La ligne qu'il a touchée en dit plus que ce qui se lit mal sur le papier.
        let nature = choix.first.flatMap { espace.fournisseur(de: $0)?.0.nature } ?? lecture.nature
        PanneauBas {
            TitrePanneau(Textes.Envoi.laquelle(choix.count, nature)).padding(.bottom, 6)
            ForEach(choix, id: \.self) { id in
                if let (f, p) = espace.fournisseur(de: id) {
                    if id != choix.first { Trait() }
                    Button { Task { await espace.trancher(id) } } label: {
                        HStack(spacing: 12) {
                            DeuxBouts {
                                NomEtSous(nom: f.nom, sous: Textes.Envoi.choix(f, p))
                            } droite: {
                                if let m = p.montant { Text(m.complet).texte(16, .semibold, .encre).monospacedDigit() }
                            }
                            Chevron()
                        }
                        .padding(.vertical, 9)
                        .frame(minHeight: 60)
                    }
                    .buttonStyle(BoutonLigne())
                }
            }
        } boutons: {
            Button(Textes.Envoi.aucune(choix.count, lecture.nature)) { Task { await espace.trancher(nil) } }.buttonStyle(BoutonSecond(large: true))
        }
    }
}

/// Le relevé d'un autre mois, ou un morceau seulement : il peut quand même partir.
private struct PanneauPasLeBon: View {
    let espace: Espace
    let lecture: Lecture
    let paiement: Paiement.ID
    var partiel = false

    var body: some View {
        let voulu = espace.fournisseur(de: paiement)
        PanneauBas {
            TitreLu(nom: voulu?.0.nom ?? Textes.Factures.nom(lecture.nature), montant: lecture.montant?.complet,
                    sous: lecture.jour.map { Textes.Envoi.periode(lecture.nature, lecture.debut, $0) } ?? Textes.Factures.nom(lecture.nature))
        } boutons: {
            VStack(spacing: 9) {
                Group {
                    if espace.quitter != nil {
                        Button(Textes.fermer) { espace.eteindre() }
                    } else if espace.prise.origine == .fichier {
                        Button(Textes.Envoi.autreFichier) { espace.autreFichier() }
                    } else {
                        Button(Textes.Envoi.reprendre) { espace.reprendrePhoto() }
                    }
                }
                .buttonStyle(BoutonPrincipal())
                Button(partiel ? Textes.Envoi.enMorceaux(lecture.nature) : Textes.Envoi.malgreTout(voulu?.1.jour?.mois ?? espace.aujourdhui.mois)) {
                    Task { await espace.trancher(paiement) }
                }
                .buttonStyle(BoutonSecond(large: true))
            }
        }
    }
}

private struct PanneauInconnu: View {
    let espace: Espace
    let lecture: Lecture

    var body: some View {
        PanneauBas {
            TitreLu(nom: lecture.fournisseur ?? Textes.Factures.nom(lecture.nature), montant: lecture.montant?.complet, sous: Textes.Envoi.pasDansLaListe(lecture.nature))
        } boutons: {
            CoteACote {
                if espace.quitter == nil {
                    Button(Textes.TicketCarte.reprendre) { espace.reprendrePhoto() }.buttonStyle(BoutonSecond())
                } else {
                    Button(Textes.fermer) { espace.eteindre() }.buttonStyle(BoutonSecond())
                }
                Button(Textes.Envoi.garder) { Task { await espace.trancher(nil) } }.buttonStyle(BoutonPrincipal())
            }
        }
    }
}

// MARK: Ça n'a pas marché

private struct PanneauRefus: View {
    let espace: Espace
    let refus: Envoi.Refus

    var body: some View {
        PanneauBas {
            VStack(alignment: .leading, spacing: 5) {
                TitrePanneau(Textes.Envoi.refus(refus))
                Text(Textes.Envoi.refusSuite(refus)).texte(15.5, .regular, .encreDouce).lineSpacing(2)
            }
        } boutons: {
            if espace.quitter != nil {
                Button(Textes.fermer) { espace.eteindre() }.buttonStyle(BoutonPrincipal())
            } else if let g = espace.gesteVise, g.genre == .fichier {
                Button(Textes.Bilan.choisir) {
                    espace.eteindre()
                    espace.choisir(.fichiers, pour: .geste(g.id))
                }
                .buttonStyle(BoutonPrincipal())
            } else {
                Button(Textes.Envoi.reprendre) { espace.reprendrePhoto() }.buttonStyle(BoutonPrincipal())
            }
        }
    }
}

private struct PanneauCoupe: View {
    let espace: Espace
    @Environment(\.openURL) private var ouvrir

    var body: some View {
        PanneauBas {
            VStack(alignment: .leading, spacing: 5) {
                TitrePanneau(Textes.Envoi.appareil)
                Text(Textes.Envoi.cameraPourquoi).texte(15.5, .regular, .encreDouce).lineSpacing(2)
            }
        } boutons: {
            CoteACote {
                Button(Textes.Factures.autrement) {
                    let but = espace.prise.but
                    espace.eteindre()
                    espace.montrer(.autrement(but))
                }
                .buttonStyle(BoutonSecond())
                Button(Textes.Envoi.camera) {
                    if let reglages = URL(string: UIApplication.openSettingsURLString) { ouvrir(reglages) }
                }
                .buttonStyle(BoutonPrincipal())
            }
        }
    }
}
