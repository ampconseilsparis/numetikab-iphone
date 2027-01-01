import Noyau
import Robot
import SwiftUI

/// Le petit robot, ses deux lignes, et à droite une autre façon de donner un papier. Sur les cartes, une flèche ramène à la photo.
struct EnTeteAccueil: View {
    let espace: Espace
    let m: Mesures
    @Environment(\.dynamicTypeSize) private var taille

    var body: some View {
        let e = espace.enTete
        HStack(spacing: 11) {
            // Le mois est complet : il est descendu marcher sur sa carte.
            if !espace.moisFini {
                Tete(e.visage, antenne: espace.antenne, regard: espace.regard)
                    .frame(width: m.etroit ? 46 : 52)
                    .shadow(color: .black.opacity(0.4), radius: 4, y: 3)
                    .transition(.opacity.combined(with: .offset(x: -20)))
            }
            mots(e)
            if espace.vue == .cartes { fleche } else { fichier }
        }
        .frame(minHeight: 50, alignment: .center)
        .padding(.horizontal, 14)
        .frame(width: m.ecran.width)
        .offset(y: m.haut)
        .dynamicTypeSize(...(.xxLarge))
    }

    private func mots(_ e: Espace.EnTete) -> some View {
        // Une phrase seule prend la place des deux lignes.
        let longue = e.sous.isEmpty && e.titre.count > 24, lignes = taille > .xLarge ? 3 : 2
        return VStack(alignment: .leading, spacing: 1) {
            titre(Text(Typo.afficher(e.titre)), longue ? 16.5 : m.etroit ? 19 : 20.5, lignes)
            if !e.sous.isEmpty { Text(Typo.afficher(e.sous)).texte(m.etroit ? 14.5 : 15.5, .medium, .white).lineLimit(lignes).minimumScaleFactor(0.8) }
        }
        .shadow(color: .black.opacity(0.55), radius: 5, y: 1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .contentTransition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits([.isHeader, .updatesFrequently])
        .onChange(of: e.titre) {
            // Sous une pochette, il ne parle pas de ce que voit l'appareil.
            if espace.pochette == nil { AccessibilityNotification.Announcement(e.sous.isEmpty ? e.titre : e.titre + ". " + e.sous).post() }
        }
    }

    /// En grand texte, un titre se serre un peu pour tenir sur sa ligne : sur deux, le détail descendait dans le cadre.
    @ViewBuilder private func titre(_ mots: Text, _ corps: CGFloat, _ lignes: Int) -> some View {
        let entier = mots.texte(corps, .bold, .white).lineLimit(lignes).minimumScaleFactor(0.78)
        if taille > .xLarge {
            ViewThatFits(in: .horizontal) {
                mots.texte(corps, .bold, .white).lineLimit(1)
                mots.texte(corps * 0.84, .bold, .white).lineLimit(1)
                entier
            }
        } else {
            entier
        }
    }

    private var fichier: some View {
        Button { espace.montrer(.autrement(espace.prise.but)) } label: {
            VStack(spacing: 2) {
                Image(systemName: Icone.fichier.rawValue).font(.system(size: 21, weight: .medium)).accessibilityHidden(true)
                Text(Textes.Accueil.fichier).font(.system(size: 13.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white)
            .frame(width: m.etroit ? 58 : 66, height: 54)
            .background { RoundedRectangle(cornerRadius: 17).fill(Color(0x180F08).opacity(0.46)) }
            .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(.white.opacity(0.18), lineWidth: 1) }
            .contentShape(.rect(cornerRadius: 17))
        }
        .buttonStyle(BoutonDuQuai())
        .accessibilityHint(Textes.Envoi.unFichierSous)
    }

    private var fleche: some View {
        Button { espace.aller(.photo) } label: {
            Image(systemName: Icone.bas.rawValue).font(.system(size: 19, weight: .bold)).foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(.white.opacity(0.2), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(BoutonDuQuai())
        .accessibilityLabel(Textes.Accueil.allerPhoto)
    }
}

/// Un bouton de l'accueil : il s'enfonce un peu sous le doigt, sans rien d'autre.
struct BoutonDuQuai: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.enfonce(configuration.isPressed) }
}

extension Espace {
    /// Tout est fait, et il y avait quelque chose à faire ce mois-ci. Ses achats pas encore lus, on ne sait pas.
    var moisFini: Bool { etat == .pret && !enPreparation && mois.map { !$0.vide } == true && carteDevant == nil }
}
