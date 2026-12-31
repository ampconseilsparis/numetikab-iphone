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
        .padding(.horizontal, 20)
        .padding(.top, m.court ? 16 : 22)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.white, in: .rect(cornerRadius: 34))
        .shadow(color: Color(0x0A0410).opacity(0.32), radius: 14, y: 10)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { espace.retourner() }
    }

    private func titre(_ texte: String) -> some View {
        Text(texte).gros(22, .encre).lineLimit(2).minimumScaleFactor(0.7).dynamicTypeSize(...(.accessibility1))
            .accessibilityAddTraits(.isHeader)
            .padding(.bottom, 8)
    }

    @ViewBuilder private func lesquelles(_ f: Fournisseur?) -> some View {
        titre(Textes.Accueil.laquelle)
        ScrollView {
            VStack(spacing: 0) {
                ForEach((f?.paiements ?? []).filter { $0.etat == nil }) { p in
                    Trait()
                    Button { espace.demanderPourquoi(p.id) } label: { ligne(p) }.buttonStyle(BoutonLigne())
                }
            }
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
        .frame(minHeight: 56)
    }

    @ViewBuilder private func pourquoi(_ id: Paiement.ID) -> some View {
        if let choix = ChoixMotif(espace, id) {
            titre(Textes.Accueil.pourquoi)
            Text(Typo.afficher(choix.titre)).texte(15.5, .regular, .gris).padding(.top, -4).padding(.bottom, 6)
            ScrollView { choix }.scrollBounceBehavior(.basedOnSize)
            choix.bouton.padding(.top, 10)
        }
    }
}
