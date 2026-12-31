import Noyau
import SwiftUI

/// Ce que le cabinet récupère tout seul, et ce qu'il pourrait récupérer aussi.
struct PageSansVous: View {
    let espace: Espace

    var body: some View {
        if let mois = espace.mois {
            Feuille {
                EnTetePage(titre: Textes.Factures.sansVous) { espace.revenir() }
                Lignes(mois.sources) { s in
                    DeuxBouts {
                        NomEtSous(nom: s.nom, sous: s.sous)
                    } droite: {
                        Text(String(s.nombre)).font(.titre(20)).foregroundStyle(Color.encre)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .frame(minHeight: 60)
                    .accessibilityElement(children: .combine)
                }
                if !mois.propositions.isEmpty {
                    TitreGroupe(Textes.Factures.aussi).padding(.top, 2)
                    Lignes(mois.propositions) { p in
                        Toggle(isOn: Binding { p.acceptee } set: { espace.confier(p.id, $0) }) { NomEtSous(nom: p.nom, sous: p.sous) }
                            .tint(Color(0x0F8F82))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .frame(minHeight: 60)
                    }
                    .sensoryFeedback(.selection, trigger: mois.sansVousBientot)
                }
            }
            .basLibre()
        }
    }
}
