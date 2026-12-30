import Noyau
import Robot
import SwiftUI

/// Le haut de l'écran : le robot, ce qu'il dit, et sa rampe de diodes. Elle garde la même hauteur partout : la feuille ne
/// bouge jamais quand on change de rubrique, qu'on ouvre une page ou un papier.
struct Bande: View {
    let espace: Espace
    /// Pendant qu'on écrit, la bande se tasse pour laisser la place au clavier.
    var tassee = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            enTete
            HStack(spacing: 15) {
                TeteVivante(espace: espace).frame(width: 142)
                Dit(parole: espace.parole, vite: espace.fige).padding(.top, 12)
            }
            .padding(.leading, 16)
            .padding(.trailing, 14)
            if tassee {
                Color.clear.frame(height: 18)
            } else {
                RampeDiodes(rampe: espace.rampe).padding(.horizontal, 22).padding(.top, 13).padding(.bottom, 12)
            }
        }
        .dynamicTypeSize(...(.accessibility1))
    }

    private var enTete: some View {
        HStack(spacing: 10) {
            Text(espace.prenom.isEmpty ? Textes.application : Textes.bonjour(espace.prenom)).texte(16.5, .semibold, .ciel)
                .lineLimit(1)
            Spacer(minLength: 8)
            coin
        }
        .frame(minHeight: 44)
        .padding(.leading, 22)
        .padding(.trailing, 16)
    }

    @ViewBuilder private var coin: some View {
        if espace.porte == .ouverte, espace.lampe != nil {
            Button { espace.quitter() } label: {
                Image(systemName: Icone.fermer.rawValue).font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 40, height: 40).background(Color.voute, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Textes.fermer)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
        } else if espace.porte == .ouverte, let societe = espace.societe {
            Button { espace.montrer(.espace) } label: {
                HStack(spacing: 7) {
                    Text(societe.nom).texte(14.5, .medium, .brume).lineLimit(1)
                    Image(systemName: Icone.personne.rawValue).font(.system(size: 18)).foregroundStyle(Color.brume)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(Textes.Compte.titre)
        }
    }
}

/// La tête, et ses yeux qui suivent le doigt.
private struct TeteVivante: View {
    let espace: Espace

    var body: some View {
        Tete(espace.parole.visage, antenne: espace.antenne, regard: espace.regard)
    }
}

/// La phrase du robot : la nouvelle arrive en glissant un peu.
struct Dit: View {
    let parole: Parole
    let vite: Bool

    var body: some View {
        // Un mot trop long pour la place ne se coupe pas : c'est la phrase qui rapetisse.
        ViewThatFits(in: .horizontal) {
            phrase(1)
            phrase(0.9)
            phrase(0.8)
            phrase(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
        .id(parole.texte)
        .transition(.asymmetric(insertion: .offset(x: 12).combined(with: .opacity), removal: .identity))
        .animation(vite ? nil : .timingCurve(0.22, 1, 0.36, 1, duration: 0.4), value: parole.texte)
        .accessibilityAddTraits(.updatesFrequently)
        .onChange(of: parole.texte) { AccessibilityNotification.Announcement(parole.texte).post() }
    }

    private func phrase(_ echelle: CGFloat) -> some View {
        let ecrit = Typo.afficher(parole.texte)
        return Equilibre {
            ecrire(ecrit, echelle).accessibilityLabel(parole.texte)
            ecrire(ecrit.replacing(" ", with: "\n"), echelle).hidden()
        }
    }

    private func ecrire(_ s: String, _ echelle: CGFloat) -> some View {
        Text(s).font(.titre(19.5 * echelle)).tracking(-0.23).lineSpacing(1).foregroundStyle(.white)
    }
}

/// La rampe sous le robot. Sa place reste réservée quand il n'y a rien à montrer.
struct RampeDiodes: View {
    let rampe: Rampe?

    var body: some View {
        ZStack {
            if let rampe {
                HStack(spacing: 0) {
                    ForEach(Array(rampe.diodes.enumerated()), id: \.offset) { i, d in
                        if i > 0 { Spacer(minLength: 0) }
                        PointDiode(diode: d)
                    }
                    if rampe.diodes.count < 24 { Spacer(minLength: 0) }
                }
                .id(rampe.sujet)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 14)
        .animation(.bref, value: rampe?.sujet)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rampe?.legende ?? "")
        .accessibilityHidden(rampe == nil)
    }
}

private struct PointDiode: View {
    let diode: Rampe.Diode

    var body: some View {
        Circle()
            .fill(couleur)
            .frame(width: 6, height: 6)
            .overlay { if diode == .vide { Circle().strokeBorder(Color.jaune, lineWidth: 1.5) } }
            .scaleEffect(diode == .neuve ? 1.25 : 1)
            .shadow(color: diode == .neuve ? Color.menthe : .clear, radius: 5)
    }

    private var couleur: Color {
        switch diode {
        case .pleine, .neuve: .menthe
        case .expliquee: .violet
        case .promise: .jaune
        case .vide: .clear
        }
    }
}
