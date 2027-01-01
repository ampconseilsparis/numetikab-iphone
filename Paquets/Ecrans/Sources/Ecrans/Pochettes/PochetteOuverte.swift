import Noyau
import SwiftUI

/// Une pochette ouverte : son nom, ce qu'il y a dedans, et les pages qui viennent par-dessus. Sa forme et sa couleur sont dessinées derrière.
struct PochetteOuverte: View {
    let espace: Espace
    let pochette: Pochette

    var body: some View {
        VStack(spacing: 0) {
            titre
            Pile(espace: espace, pochette: pochette) { dedans } dessus: { page($0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
    }

    private var titre: some View {
        HStack(spacing: 11) {
            Image(systemName: pochette.dessin.rawValue).font(.system(size: 23, weight: .semibold)).foregroundStyle(pochette.encre)
                .frame(width: 28)
                .accessibilityHidden(true)
            Text(pochette.nom).gros(25, pochette.encre).lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if pochette == .cabinet { rond(.personne, Textes.Accueil.compte) { espace.montrer(.espace) } }
            rond(.bas, Textes.Accueil.refermer) { espace.toucher(pochette) }
        }
        .dynamicTypeSize(...(.accessibility2))
        .padding(.leading, 20)
        .padding(.trailing, 10)
        .padding(.top, 8)
        .frame(minHeight: 58)
    }

    private func rond(_ icone: Icone, _ nom: String, _ toucher: @escaping () -> Void) -> some View {
        Button(action: toucher) {
            Image(systemName: icone.rawValue).font(.system(size: 21, weight: .semibold)).foregroundStyle(pochette.encre)
                .frame(width: 46, height: 46)
                .contentShape(.circle)
        }
        .buttonStyle(BoutonDoux())
        .accessibilityLabel(nom)
    }

    @ViewBuilder private var dedans: some View {
        switch pochette {
        case .releves: PochetteReleves(espace: espace)
        case .achats: PochetteAchats(espace: espace)
        case .documents: PochetteDocuments(espace: espace)
        case .cabinet: PochetteCabinet(espace: espace)
        }
    }

    @ViewBuilder private func page(_ p: Page) -> some View {
        switch p {
        case .sansVous: PageSansVous(espace: espace)
        case .annee: PageAnnee(espace: espace)
        case .geste(let id): PageGeste(espace: espace, id: id)
        case .fournisseur(let clef): PageFournisseur(espace: espace, clef: clef)
        case .rayon(let id): PageRayon(espace: espace, id: id)
        case .equipe: PageEquipe(espace: espace)
        case .salarie(let id): PageSalarie(espace: espace, id: id)
        case .bulletins: PageBulletins(espace: espace)
        case .embauche: PageEmbauche(espace: espace)
        case .lot(let id): PageLot(espace: espace, id: id)
        }
    }
}

private extension Pochette {
    var dessin: Icone {
        switch self {
        case .releves: .banque
        case .achats: .achats
        case .documents: .documents
        case .cabinet: .parler
        }
    }
}
