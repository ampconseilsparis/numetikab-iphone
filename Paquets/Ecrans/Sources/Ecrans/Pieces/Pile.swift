import Noyau
import SwiftUI

/// Les pages d'une rubrique, l'une sur l'autre. On revient d'un balayage depuis le bord gauche.
struct Pile<Racine: View, Dessus: View>: View {
    let espace: Espace
    let onglet: Onglet
    @ViewBuilder let racine: Racine
    @ViewBuilder let dessus: (Page) -> Dessus
    @State private var tire: CGFloat = 0

    var body: some View {
        let pages = espace.chemins[onglet] ?? []
        ZStack {
            Color.fond.ignoresSafeArea()
            racine
                .offset(x: pages.isEmpty ? 0 : -90 + tire * 0.23)
                .accessibilityHidden(!pages.isEmpty)
                .allowsHitTesting(pages.isEmpty)
            ForEach(Array(pages.enumerated()), id: \.element) { i, page in
                let derniere = i == pages.count - 1
                dessus(page)
                    .background { Color.fond.ignoresSafeArea() }
                    .offset(x: derniere ? tire : -90 + tire * 0.23)
                    .accessibilityHidden(!derniere)
                    .allowsHitTesting(derniere)
                    .accessibilityAction(.escape) { espace.revenir() }
                    .transition(.move(edge: .trailing))
                    .zIndex(Double(i + 1))
            }
        }
        .overlay(alignment: .leading) {
            if !pages.isEmpty {
                Color.clear.frame(width: 22).contentShape(.rect).gesture(balayage).ignoresSafeArea().accessibilityHidden(true)
            }
        }
    }

    private var balayage: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { tire = max(0, $0.translation.width) }
            .onEnded { g in
                let part = g.predictedEndTranslation.width > 170
                withAnimation(.glisse) { tire = 0 }
                if part { espace.revenir() }
            }
    }
}

/// Le haut d'une page : revenir, et son nom.
struct EnTetePage: View {
    let titre: String
    var genre: Genre?
    let revenir: () -> Void

    var body: some View {
        Button(action: revenir) {
            HStack(spacing: 12) {
                Image(systemName: Icone.retour.rawValue).font(.system(size: 18, weight: .semibold))
                if let genre { PastilleGenre(genre, cote: 36) }
                Text(titre).font(.titre(20)).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.encre)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(titre)
        .accessibilityHint(Textes.retour)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Le contenu d'une page, qui défile dans la feuille.
struct Feuille<Contenu: View>: View {
    /// Quelque chose vient d'apparaître en haut : la page y remonte.
    var remonte = false
    @ViewBuilder let contenu: Contenu
    @State private var ou = ScrollPosition(edge: .top)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 13) { contenu }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollPosition($ou)
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: remonte) { if remonte { withAnimation(.glisse) { ou.scrollTo(edge: .top) } } }
    }
}
