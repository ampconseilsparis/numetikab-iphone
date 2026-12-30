import Noyau
import SwiftUI

/// Un panneau blanc posé en bas de l'écran. Il se tire vers le bas pour se fermer.
struct PanneauBas<Contenu: View, Boutons: View>: View {
    /// Vide quand le panneau fait partie de l'écran : il ne se ferme pas.
    var fermer: (() -> Void)?
    /// Ce que le client vient de choisir : si le panneau défile, il descend jusqu'à l'explication.
    var choix: AnyHashable?
    @ViewBuilder let contenu: Contenu
    /// Toujours sous le pouce, même quand le reste défile.
    @ViewBuilder let boutons: Boutons
    @State private var tire: CGFloat = 0
    @State private var ou = ScrollPosition(edge: .top)

    var body: some View {
        VStack(spacing: 0) {
            // Petit iPhone, ou grand texte : les lignes se serrent d'abord, et ne défilent que si ça ne suffit pas.
            ViewThatFits(in: .vertical) {
                interieur(serre: false)
                interieur(serre: true)
                ScrollView { interieur(serre: true).padding(.bottom, 12) }
                    .scrollPosition($ou)
                    .scrollBounceBehavior(.basedOnSize)
                    .overlay(alignment: .bottom) {
                        LinearGradient(colors: [.white.opacity(0), .white], startPoint: .top, endPoint: .bottom).frame(height: 14).allowsHitTesting(false)
                    }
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
        .onChange(of: choix) { withAnimation(.glisse) { ou.scrollTo(edge: .bottom) } }
        // Il monte d'un seul bloc, son texte avec lui.
        .geometryGroup()
    }

    private func interieur(serre: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) { contenu }
            .padding(.horizontal, 20)
            .padding(.top, serre ? 16 : 22)
            .padding(.bottom, serre ? 4 : 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.serre, serre)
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

nonisolated extension EnvironmentValues {
    /// Le panneau manque de place : ses lignes se serrent un peu.
    @Entry var serre = false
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
        // La liste s'estompe sous les boutons, sans trait, sur tous les iOS.
        .scrollEdgeEffectStyle(.soft, for: .bottom)
    }
}
