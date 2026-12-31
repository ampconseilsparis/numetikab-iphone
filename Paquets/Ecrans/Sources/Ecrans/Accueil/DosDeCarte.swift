import Noyau
import SwiftUI

/// L'envers d'une carte : lequel lui manque, puis pourquoi.
struct DosDeCarte: View {
    let espace: Espace
    let dos: Dos
    let m: Mesures

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch dos {
            case .lesquelles(let id): lesquelles(espace.fournisseur(id))
            case .pourquoi(let id): pourquoi(id)
            }
        }
        .padding(.top, m.court ? 7 : 12)
        .padding(.bottom, m.court ? 12 : 16)
        .frame(width: m.dos.width, height: m.dos.height, alignment: .topLeading)
        .background { RoundedRectangle(cornerRadius: 34).fill(.white).shadow(color: Color(0x0A0410).opacity(0.32), radius: 14, y: 10) }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { espace.retourner() }
    }

    /// La question, et la flèche qui retourne la carte.
    private func titre(_ texte: String, _ sous: String = "") -> some View {
        HStack(alignment: .top, spacing: 0) {
            Button { espace.retourner() } label: {
                Image(systemName: Icone.retour.rawValue).font(.system(size: 19, weight: .bold)).foregroundStyle(Color.encre)
                    .frame(width: 48, height: 48)
                    .contentShape(.rect)
            }
            .buttonStyle(BoutonDuQuai())
            .accessibilityLabel(Textes.retour)
            VStack(alignment: .leading, spacing: 2) {
                Text(texte).gros(22, .encre).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                if !sous.isEmpty { Text(Typo.afficher(sous)).texte(15.5, .regular, .gris) }
            }
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 10)
        }
        .dynamicTypeSize(...(.accessibility1))
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 5)
        .padding(.trailing, 18)
    }

    @ViewBuilder private func lesquelles(_ f: Fournisseur?) -> some View {
        titre(Textes.Accueil.laquelle, f?.nom ?? "").padding(.bottom, 10)
        ScrollView {
            VStack(spacing: 0) {
                ForEach((f?.paiements ?? []).filter { $0.etat == nil }) { p in
                    Trait()
                    Button { espace.demanderPourquoi(p.id) } label: { ligne(p) }.buttonStyle(BoutonLigne())
                }
                Trait()
            }
            .padding(.horizontal, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func ligne(_ p: Paiement) -> some View {
        HStack(spacing: 12) {
            DeuxBouts {
                Text(p.jour?.long ?? Textes.Envoi.sansMontant).texte(17, .semibold, .encre)
            } droite: {
                if let montant = p.montant { Text(montant.complet).texte(19, .bold, .encre).monospacedDigit() }
            }
            Chevron()
        }
        .padding(.horizontal, 4)
        .frame(minHeight: m.court ? 58 : 66)
    }

    @ViewBuilder private func pourquoi(_ id: Paiement.ID) -> some View {
        if let choix = ChoixMotif(espace, id) {
            titre(Textes.Accueil.pourquoi, choix.titre)
            SerreOuDefile(choix: AnyHashable(choix.motif)) { _ in
                choix.padding(.horizontal, 20).padding(.vertical, 6)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            choix.bouton.fixedSize(horizontal: false, vertical: true).padding(.horizontal, 16).padding(.top, 6)
        }
    }
}
