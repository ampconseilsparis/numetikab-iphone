import Noyau
import SwiftUI

/// Un bouton posé dans une pochette : plein, ou cerné d'un trait.
struct BoutonPoche: ButtonStyle {
    let encre: Color
    var fond = Color.clear
    var contour = Color.clear
    var trait: CGFloat = 2

    /// Sur la couleur de la pochette : « Choisir le PDF », puis « En photo ».
    static let blanc = BoutonPoche(encre: .encre, fond: .white)
    static let cerne = BoutonPoche(encre: .white, contour: .white.opacity(0.62))
    /// Sur la feuille blanche : « Photo », puis « Fichier ».
    static let fonce = BoutonPoche(encre: .white, fond: .encre)
    static let clair = BoutonPoche(encre: .encre, fond: .white, contour: Color(0xD9DEEA), trait: 1.5)

    func makeBody(configuration: Configuration) -> some View {
        // Son nom tient sur une ligne, un peu plus petit s'il le faut.
        ViewThatFits(in: .horizontal) {
            configuration.label.texte(16, .semibold).lineLimit(1)
            configuration.label.texte(14.5, .semibold).lineLimit(1)
            configuration.label.texte(14.5, .semibold)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(encre)
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(fond, in: .rect(cornerRadius: 17))
        .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(contour, lineWidth: trait) }
        .contentShape(.rect(cornerRadius: 17))
        .enfonce(configuration.isPressed)
    }
}

/// Des boutons côte à côte, chacun avec sa part de la place. En très grand texte, l'un sous l'autre.
struct BoutonsPoche<Boutons: View>: View {
    let parts: [CGFloat]
    @ViewBuilder let boutons: Boutons
    @Environment(\.dynamicTypeSize) private var taille

    var body: some View {
        let mise = taille.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 7)) : AnyLayout(Parts(parts: parts))
        mise { boutons }
    }
}

/// « Je ne l'ai pas » est plus long que « Photo » : chacun reçoit sa part.
private nonisolated struct Parts: Layout {
    let parts: [CGFloat]
    private var ecart: CGFloat { 7 }

    private func largeurs(_ total: CGFloat, _ n: Int) -> [CGFloat] {
        let places = (0..<n).map { parts.indices.contains($0) ? parts[$0] : 1 }
        let somme = max(1, places.reduce(0, +)), reste = max(0, total - ecart * CGFloat(max(0, n - 1)))
        return places.map { reste * $0 / somme }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let total = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 52)).width
        let hauts = zip(subviews, largeurs(total, subviews.count)).map { vue, large in vue.sizeThatFits(ProposedViewSize(width: large, height: nil)).height }
        return CGSize(width: total, height: hauts.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (vue, large) in zip(subviews, largeurs(bounds.width, subviews.count)) {
            vue.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: large, height: bounds.height))
            x += large + ecart
        }
    }
}

/// Un contenu qui défile, et qui remplit au moins toute la hauteur.
struct Defile<Contenu: View>: View {
    /// Par où il commence : en haut, ou au dernier échange.
    var depart = UnitPoint.top
    /// Ce qui reste en place quand le clavier s'ouvre, ou qu'une ligne s'ajoute.
    var tient: UnitPoint?
    @ViewBuilder let contenu: Contenu

    var body: some View {
        GeometryReader { g in
            ScrollView {
                VStack(spacing: 0) { contenu }
                    .frame(maxWidth: .infinity, minHeight: g.size.height, alignment: .top)
            }
            .defaultScrollAnchor(depart, for: .initialOffset)
            .defaultScrollAnchor(tient, for: .sizeChanges)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// Le titre d'un groupe, posé sur la couleur de la pochette.
struct TitrePoche: View {
    let texte: String
    let encre: Color

    var body: some View {
        Text(texte).texte(18, .bold, encre)
            .padding(.leading, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// « Reçu », avec sa coche verte.
struct MotRecu: View {
    let texte: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: Icone.coche.rawValue).font(.system(size: 14, weight: .heavy)).accessibilityHidden(true)
            Text(texte).texte(16, .semibold)
        }
        .foregroundStyle(Color.arrive)
    }
}

extension Color {
    /// Le vert de « Reçu », sur du blanc.
    static let arrive = Color(0x08704F)
}
