import Noyau
import SwiftUI

/// Un panneau blanc posé en bas de l'écran. Il se tire vers le bas pour se fermer.
struct PanneauBas<Contenu: View, Boutons: View>: View {
    /// Vide quand le panneau fait partie de l'écran : il ne se ferme pas.
    var fermer: (() -> Void)?
    @ViewBuilder let contenu: Contenu
    /// Toujours sous le pouce, même quand le reste défile.
    @ViewBuilder let boutons: Boutons
    @State private var tire: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            // Le contenu défile seulement s'il ne tient pas : grand texte, ou petit iPhone.
            ViewThatFits(in: .vertical) {
                interieur
                ScrollView { interieur }.scrollBounceBehavior(.basedOnSize)
            }
            VStack(spacing: 2) { boutons }.padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)
                .fill(.white)
                .shadow(color: Color(0x050D20).opacity(0.28), radius: 24, y: -4)
                .padding(.bottom, -80)
                .ignoresSafeArea(edges: .bottom)
        }
        .offset(y: tire)
        .gesture(glisser, isEnabled: fermer != nil)
        .accessibilityAddTraits(fermer == nil ? [] : .isModal)
        .accessibilityAction(.escape) { fermer?() }
    }

    private var interieur: some View {
        VStack(alignment: .leading, spacing: 0) { contenu }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var glisser: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { tire = max(0, $0.translation.height) }
            .onEnded { g in
                if g.predictedEndTranslation.height > 160 { fermer?() }
                withAnimation(.bref) { tire = 0 }
            }
    }
}

/// Le titre d'un panneau.
struct TitrePanneau: View {
    let texte: String
    init(_ texte: String) { self.texte = texte }

    var body: some View {
        Text(texte).font(.titre(18.5)).foregroundStyle(Color.encre)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Des boutons côte à côte. En très grand texte, l'un sous l'autre.
struct CoteACote<Boutons: View>: View {
    @ViewBuilder let boutons: Boutons
    @Environment(\.dynamicTypeSize) private var taille

    var body: some View {
        let mise = taille.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        mise { boutons }
    }
}

/// Le bas d'une page : les boutons restent sous le pouce, la liste passe dessous.
extension View {
    func bas(@ViewBuilder _ boutons: () -> some View) -> some View {
        safeAreaBar(edge: .bottom, spacing: 0) {
            boutons().padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 10)
        }
    }
}
