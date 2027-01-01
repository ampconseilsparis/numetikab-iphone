import Noyau
import Robot
import SwiftUI

/// Un papier ne se range pas tout seul : la question se pose en bas, par-dessus n'importe quel écran.
struct Questions: View {
    let espace: Espace

    var body: some View {
        ZStack(alignment: .bottom) {
            if espace.prise.etape.demande {
                // Sur la photo, le papier dont on parle reste bien visible.
                Color.nuit.opacity(espace.vue == .photo ? 0.12 : 0.5).ignoresSafeArea().accessibilityHidden(true).transition(.opacity)
                panneau.transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    @ViewBuilder private var panneau: some View {
        switch espace.prise.etape {
        case .carte(let l, let force): PanneauTicketCarte(espace: espace, lecture: l, force: force)
        case .doute(let l, let choix): PanneauDoute(espace: espace, lecture: l, choix: choix)
        case .autreMois(let l, let p): PanneauPasLeBon(espace: espace, lecture: l, paiement: p)
        case .partiel(let l, let p): PanneauPasLeBon(espace: espace, lecture: l, paiement: p, partiel: true)
        case .refus(let r): PanneauRefus(espace: espace, refus: r)
        case .vise, .net, .prend, .lit, .coupe: EmptyView()
        }
    }
}

/// Le petit robot, ce qu'il demande, et la croix : ce papier n'est pas gardé.
private struct EnTeteDeQuestion: View {
    let espace: Espace

    var body: some View {
        HStack(spacing: 11) {
            Tete(espace.parole.visage, antenne: .jaune).frame(width: 46)
            Text(espace.parole.texte).texte(15.5, .medium, .encreDouce).lineSpacing(1).frame(maxWidth: .infinity, alignment: .leading)
            Button { espace.renoncer() } label: {
                Image(systemName: Icone.fermer.rawValue).font(.system(size: 14, weight: .bold)).foregroundStyle(Color.gris)
                    .frame(width: 44, height: 44)
                    .background(Color.trait, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Textes.fermer)
        }
        .padding(.bottom, 14)
        if espace.prise.refaire > 0 {
            Text(Textes.Envoi.aRefaire(espace.prise.refaire)).texte(15, .medium, .ambreFonce).lineSpacing(2).padding(.bottom, 12)
        }
    }
}

// MARK: C'est le ticket de carte

private struct PanneauTicketCarte: View {
    let espace: Espace
    let lecture: Lecture
    let force: Bool

    var body: some View {
        PanneauBas(fermer: { espace.renoncer() }, choix: AnyHashable(force)) {
            EnTeteDeQuestion(espace: espace)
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
                    Button(Textes.TicketCarte.double, action: doubler).buttonStyle(BoutonPrincipal())
                    Button(Textes.TicketCarte.jeSais) { Task { await espace.accepterTicket(lecture) } }.buttonStyle(BoutonSecond(large: true))
                }
            } else {
                CoteACote {
                    Button(Textes.TicketCarte.double, action: doubler).buttonStyle(BoutonSecond())
                    Button(Textes.TicketCarte.reprendre) { espace.reprendrePhoto() }.buttonStyle(BoutonPrincipal())
                }
                Button(Textes.TicketCarte.jeNaiQueCa) { espace.avertir(lecture) }.buttonStyle(BoutonLien())
            }
        }
    }

    private func doubler() { Task { await espace.demanderDouble() } }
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
        PanneauBas(fermer: { espace.renoncer() }) {
            EnTeteDeQuestion(espace: espace)
            TitrePanneau(Textes.Envoi.laquelle(choix.count, nature)).padding(.bottom, 6)
            ForEach(choix, id: \.self) { id in
                if let (f, p) = espace.fournisseur(de: id) {
                    if id != choix.first { Trait() }
                    Button { Task { await espace.trancher(id) } } label: { ligne(f, p) }.buttonStyle(BoutonLigne())
                }
            }
        } boutons: {
            Button(Textes.Envoi.aucune(choix.count, lecture.nature)) { Task { await espace.trancher(nil) } }.buttonStyle(BoutonSecond(large: true))
        }
    }

    private func ligne(_ f: Fournisseur, _ p: Paiement) -> some View {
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
}

/// Le relevé d'un autre mois, ou un morceau seulement : il peut quand même partir.
private struct PanneauPasLeBon: View {
    let espace: Espace
    let lecture: Lecture
    let paiement: Paiement.ID
    var partiel = false

    var body: some View {
        let voulu = espace.fournisseur(de: paiement), nom = Textes.Factures.nom(lecture.nature)
        PanneauBas(fermer: { espace.renoncer() }) {
            EnTeteDeQuestion(espace: espace)
            TitreLu(nom: voulu?.0.nom ?? nom, montant: lecture.montant?.complet, sous: lecture.jour.map { Textes.Envoi.periode(lecture.nature, lecture.debut, $0) } ?? nom)
        } boutons: {
            VStack(spacing: 9) {
                Group {
                    if espace.prise.origine == .fichier {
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

// MARK: Ça n'a pas marché

private struct PanneauRefus: View {
    let espace: Espace
    let refus: Envoi.Refus

    var body: some View {
        PanneauBas(fermer: { espace.renoncer() }) {
            EnTeteDeQuestion(espace: espace)
            VStack(alignment: .leading, spacing: 5) {
                TitrePanneau(Textes.Envoi.refus(refus))
                Text(Textes.Envoi.refusSuite(refus)).texte(15.5, .regular, .encreDouce).lineSpacing(2)
            }
        } boutons: {
            if let g = espace.gesteVise, g.genre == .fichier, !g.unParUn {
                Button(Textes.Bilan.choisir) { espace.choisir(.fichiers, pour: .geste(g.id)) }.buttonStyle(BoutonPrincipal())
            } else if espace.prise.origine == .fichier {
                Button(Textes.Envoi.autreFichier) { espace.autreFichier() }.buttonStyle(BoutonPrincipal())
            } else {
                Button(Textes.Envoi.reprendre) { espace.reprendrePhoto() }.buttonStyle(BoutonPrincipal())
            }
        }
    }
}

/// L'appareil photo est coupé dans les réglages. Le quai reste libre : tout le reste marche.
struct PanneauCoupe: View {
    let espace: Espace
    let m: Mesures
    @Environment(\.openURL) private var ouvrir

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TitrePanneau(Textes.Envoi.appareil).padding(.bottom, 5)
            Text(Textes.Envoi.cameraPourquoi).texte(15.5, .regular, .encreDouce).lineSpacing(2).minimumScaleFactor(0.7).padding(.bottom, 16)
            VStack(spacing: 9) {
                Button(Textes.Envoi.camera) {
                    if let reglages = URL(string: UIApplication.openSettingsURLString) { ouvrir(reglages) }
                }
                .buttonStyle(BoutonPrincipal())
                Button(Textes.Factures.autrement) { espace.montrer(.autrement(espace.prise.but)) }.buttonStyle(BoutonSecond(large: true))
            }
        }
        .padding(20)
        .frame(width: m.ecran.width - 40)
        .background { RoundedRectangle(cornerRadius: 28).fill(.white).shadow(color: .black.opacity(0.3), radius: 16, y: 8) }
        .dynamicTypeSize(...(.accessibility1))
        .position(x: m.ecran.width / 2, y: m.vide.midY)
    }
}
