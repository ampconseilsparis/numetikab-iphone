import Noyau
import Robot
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
    @Environment(\.pose) private var immobile

    var body: some View {
        VStack(spacing: 0) {
            SerreOuDefile(choix: choix) { serre in
                VStack(alignment: .leading, spacing: 0) { contenu }
                    .padding(.horizontal, 20)
                    .padding(.top, serre ? 16 : 22)
                    .padding(.bottom, serre ? 4 : 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Entier { VStack(spacing: 2) { boutons }.padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 10) }
        }
        .frame(maxWidth: .infinity)
        .background { FondPanneau() }
        .offset(y: tire)
        .gesture(glisser, isEnabled: fermer != nil)
        .accessibilityAddTraits(fermer == nil ? [] : .isModal)
        .accessibilityAction(.escape) { fermer?() }
        // Il monte d'un seul bloc, son texte avec lui.
        .geometryGroup()
    }

    private var glisser: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { tire = max(0, $0.translation.height) }
            .onEnded { g in
                if g.predictedEndTranslation.height > 160 { fermer?() }
                withAnimation(immobile ? nil : Animation.bref) { tire = 0 }
            }
    }
}

/// Petit iPhone, ou grand texte : les lignes se serrent d'abord, et ne défilent que si ça ne suffit pas.
struct SerreOuDefile<Contenu: View>: View {
    /// Ce que le client vient de choisir : si ça défile, on descend jusqu'à l'explication.
    var choix: AnyHashable?
    /// Vrai quand les lignes se serrent.
    @ViewBuilder let contenu: (Bool) -> Contenu
    @State private var ou = ScrollPosition()
    /// Sa réponse à l'ouverture.
    @State private var premier: AnyHashable?
    @Environment(\.pose) private var immobile

    var body: some View {
        ViewThatFits(in: .vertical) {
            interieur(serre: false)
            interieur(serre: true)
            ScrollView { interieur(serre: true).padding(.bottom, 12) }
                .scrollPosition($ou)
                // L'explication n'a plus tenu : la liste se met à défiler, déjà en bas.
                .defaultScrollAnchor(premier == nil || choix == premier ? .top : .bottom, for: .initialOffset)
                .scrollBounceBehavior(.basedOnSize)
                // Ce qui dépasse s'efface, en haut comme en bas.
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 14)
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 14)
                    }
                }
        }
        .onAppear { premier = choix }
        .onChange(of: choix) { withAnimation(immobile ? nil : Animation.glisse) { ou.scrollTo(edge: .bottom) } }
    }

    private func interieur(serre: Bool) -> some View {
        Entier { contenu(serre) }.environment(\.serre, serre)
    }
}

/// Le blanc d'un panneau, jusqu'en bas de l'écran.
struct FondPanneau: View {
    var body: some View {
        UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)
            .fill(.white)
            .shadow(color: Color(0x050D20).opacity(0.28), radius: 24, y: -4)
            .padding(.bottom, -80)
            .ignoresSafeArea(edges: .bottom)
    }
}

/// Une hauteur ronde. Sans elle, ce qui tient tout juste à la mesure ne tient plus au dessin.
/// Et toute la hauteur qu'il faut : au point près, une phrase de deux lignes serait coupée sur une seule.
private nonisolated struct Entier: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let t = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) else { return .zero }
        return CGSize(width: t.width, height: t.height.rounded(.up))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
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
        Text(texte).texte(20, .bold, .encre)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Des boutons côte à côte. En très grand texte, l'un sous l'autre.
struct CoteACote<Boutons: View>: View {
    var bord = HorizontalAlignment.center
    @ViewBuilder let boutons: Boutons
    @Environment(\.dynamicTypeSize) private var taille

    var body: some View {
        let mise = taille.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: bord, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        mise { boutons }
    }
}

/// Le bas d'une page : les boutons restent sous le pouce, la liste s'efface derrière eux.
extension View {
    /// Une page sans bouton : elle s'efface en bas.
    func basLibre() -> some View { bas { Color.clear.frame(height: 0) } }

    func bas(@ViewBuilder _ boutons: () -> some View) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            boutons().padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 10)
                .background {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.fond.opacity(0), .fond], startPoint: .top, endPoint: .bottom).frame(height: 22)
                        Color.fond
                    }
                    .padding(.top, -14)
                    .ignoresSafeArea(edges: .bottom)
                }
        }
    }
}
