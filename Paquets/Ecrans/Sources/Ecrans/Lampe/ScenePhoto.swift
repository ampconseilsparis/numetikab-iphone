import Noyau
import SwiftUI

/// Prendre un papier en photo, puis voir ce que le robot en a compris.
struct ScenePhoto: View {
    let espace: Espace
    private static let bas: CGFloat = 126

    var body: some View {
        let lu = !vise
        ZStack(alignment: .bottom) {
            if espace.prise.etape != .coupe {
                espace.appareil.image(espace.sujet, vus: espace.prise.vus, lu: lu, bas: lu || espace.partage != nil ? 0 : Self.bas)
                    .accessibilityLabel(lu ? "" : Textes.Voix.viseur)
            }
            Group {
                switch espace.prise.etape {
                case .vise, .net, .lit: if espace.partage == nil { commandes }
                case .lus(let ids): PanneauLus(espace: espace, papiers: ids.compactMap(espace.papier))
                case .carte(let l, let force): PanneauTicketCarte(espace: espace, lecture: l, force: force)
                case .doute(let l, let choix): PanneauDoute(espace: espace, lecture: l, choix: choix)
                case .inconnu(let l): PanneauInconnu(espace: espace, lecture: l)
                case .bonne(let l): PanneauBonne(espace: espace, lecture: l)
                case .refus(let r): PanneauRefus(espace: espace, refus: r)
                case .coupe: PanneauCoupe(espace: espace)
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private var vise: Bool {
        switch espace.prise.etape {
        case .vise, .net, .lit: true
        default: false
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

    /// Plusieurs papiers d'un coup : seulement pour le mois, et s'il en reste au moins deux.
    private var peutPlusieurs: Bool {
        guard case .papier = espace.prise.but else { return false }
        return (espace.mois?.reste ?? 2) > 1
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
                    TitreLu(nom: Textes.Envoi.papiers(papiers.count), montant: total(\.montant).complet, sous: Textes.Envoi.baisse(total(\.tva)))
                }
                Trajet(papiers, aujourdhui: espace.aujourdhui).padding(.top, 12)
            }
        } boutons: {
            if let partage = espace.partage {
                CoteACote {
                    Button(Textes.Partage.ouvrir) { partage.ouvrir() }.buttonStyle(BoutonSecond())
                    Button(Textes.Partage.revenir) { partage.revenir() }.buttonStyle(BoutonPrincipal())
                }
            } else if (espace.mois?.reste ?? 0) > 0 {
                CoteACote {
                    Button(Textes.Envoi.terminer) { espace.eteindre() }.buttonStyle(BoutonSecond())
                    Button(Textes.Envoi.suivante) { espace.suivante() }.buttonStyle(BoutonPrincipal())
                }
            } else {
                Button(Textes.Envoi.derniere) { espace.eteindre() }.buttonStyle(BoutonPrincipal())
            }
        }
    }

    private func total(_ quoi: KeyPath<Papier, Montant?>) -> Montant { papiers.compactMap { $0[keyPath: quoi] }.reduce(.zero, +) }

    private func sous(_ p: Papier) -> String {
        if p.nature == .releve { return Textes.Envoi.releveComplet(p.jour.mois, fin: p.jour.jour) }
        return p.tva.map(Textes.Envoi.baisse) ?? Textes.Envoi.description(p)
    }
}

// MARK: C'est le ticket de carte

private struct PanneauTicketCarte: View {
    let espace: Espace
    let lecture: Lecture
    let force: Bool

    var body: some View {
        PanneauBas {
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
        } boutons: {
            if force {
                VStack(spacing: 9) {
                    Button(Textes.TicketCarte.double) { Task { await espace.demanderDouble() } }.buttonStyle(BoutonPrincipal())
                    Button(Textes.TicketCarte.jeSais) { Task { await espace.accepterTicket(lecture) } }.buttonStyle(BoutonSecond(large: true))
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

private struct PanneauBonne: View {
    let espace: Espace
    let lecture: Lecture

    var body: some View {
        PanneauBas {
            VStack(alignment: .leading, spacing: 4) {
                TitrePanneau(Textes.TicketCarte.complet)
                Text(Textes.TicketCarte.completSous).texte(15, .regular, .encreDouce)
            }
            .padding(.bottom, 12)
            Mentions(lecture: lecture)
        } boutons: {
            Button(Textes.continuer) { espace.terminerGeste() }.buttonStyle(BoutonPrincipal())
        }
    }
}

// MARK: Un doute

private struct PanneauDoute: View {
    let espace: Espace
    let lecture: Lecture
    let choix: [Paiement.ID]

    var body: some View {
        PanneauBas {
            TitrePanneau(Textes.Envoi.laquelle).padding(.bottom, 6)
            ForEach(choix, id: \.self) { id in
                if let (f, p) = espace.fournisseur(de: id) {
                    if id != choix.first { Trait() }
                    Button { Task { await espace.trancher(id) } } label: {
                        HStack(spacing: 12) {
                            DeuxBouts {
                                NomEtSous(nom: f.nom, sous: Textes.Envoi.paye(p))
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
            Button(choix.count == 2 ? Textes.Envoi.aucune : Textes.Envoi.aucuneListe) { Task { await espace.trancher(nil) } }
                .buttonStyle(BoutonSecond(large: true))
        }
    }
}

private struct PanneauInconnu: View {
    let espace: Espace
    let lecture: Lecture

    var body: some View {
        PanneauBas {
            TitreLu(nom: lecture.fournisseur ?? Textes.Factures.nom(lecture.nature), montant: lecture.montant?.complet, sous: Textes.Envoi.pasDansLaListe)
        } boutons: {
            CoteACote {
                Button(Textes.TicketCarte.reprendre) { espace.reprendrePhoto() }.buttonStyle(BoutonSecond())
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
            Button(Textes.Envoi.reprendre) { espace.reprendrePhoto() }.buttonStyle(BoutonPrincipal())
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
