import Noyau
import Robot
import SwiftUI

/// Les pages d'une pochette : chacune glisse de la droite, sur une feuille claire. On revient d'un balayage depuis le bord gauche.
struct Pile<Racine: View, Dessus: View>: View {
    let espace: Espace
    let pochette: Pochette
    @ViewBuilder let racine: Racine
    @ViewBuilder let dessus: (Page) -> Dessus
    @State private var tire: CGFloat = 0

    var body: some View {
        let pages = espace.chemins[pochette] ?? []
        ZStack {
            racine
                .offset(x: pages.isEmpty ? 0 : recul)
                // Derrière les coins ronds de la feuille, on ne voit que la pochette.
                .opacity(pages.isEmpty ? 1 : visible)
                .accessibilityHidden(!pages.isEmpty)
                .allowsHitTesting(pages.isEmpty)
            ForEach(Array(pages.enumerated()), id: \.element) { i, page in
                let derniere = i == pages.count - 1
                dessus(page)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background { Color.fond.ignoresSafeArea(edges: .bottom) }
                    .clipShape(FeuilleDePage())
                    .offset(x: derniere ? tire : recul)
                    .opacity(derniere ? 1 : visible)
                    .accessibilityHidden(!derniere)
                    .allowsHitTesting(derniere)
                    .accessibilityAction(.escape) { espace.revenir() }
                    .transition(.move(edge: .trailing))
                    .zIndex(Double(i + 1))
            }
        }
        .overlay(alignment: .leading) {
            if !pages.isEmpty {
                Color.clear.frame(width: 22).contentShape(.rect).gesture(balayage).accessibilityHidden(true)
            }
        }
    }

    /// Ce qui est dessous recule un peu, et revient avec le doigt.
    private var recul: CGFloat { -90 + tire * 0.23 }
    private var visible: Double { min(1, Double(tire) / 200) }

    private var balayage: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { tire = max(0, $0.translation.width) }
            .onEnded { g in
                let part = g.predictedEndTranslation.width > 170
                withAnimation(espace.mouvement(.glisse)) { tire = 0 }
                if part { espace.revenir() }
            }
    }
}

/// Deux coins ronds en haut. Le bas déborde : la feuille touche toujours le bord de la pochette.
private nonisolated struct FeuilleDePage: Shape {
    func path(in r: CGRect) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28).path(in: CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height + 140))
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
    @Environment(\.pose) private var immobile

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 13) { contenu }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollPosition($ou)
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: remonte) { if remonte { withAnimation(immobile ? nil : Animation.glisse) { ou.scrollTo(edge: .top) } } }
    }
}
