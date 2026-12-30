import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// La nuit : une lueur bleue derrière la tête du robot, et le reste s'éteint.
struct FondNuit: View {
    var body: some View {
        Color.nuit
            .overlay(alignment: .topLeading) {
                EllipticalGradient(
                    stops: [.init(color: Color(0x1F4E93), location: 0), .init(color: Color(0x142F5E), location: 0.46), .init(color: .nuit, location: 1)],
                    center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5
                )
                .frame(width: 660, height: 460)
                .offset(x: 88 - 330, y: 138 - 230)
            }
            .clipped()
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

/// La lumière qui descend de la tête du robot jusqu'au papier.
struct Faisceau: View {
    var body: some View {
        FormeFaisceau()
            .fill(LinearGradient(stops: [
                .init(color: Color.menthe.opacity(0.44), location: 0),
                .init(color: Color.menthe.opacity(0.2), location: 0.45),
                .init(color: Color.menthe.opacity(0.02), location: 1),
            ], startPoint: .top, endPoint: .bottom))
            .frame(width: 290, height: 350)
            .accessibilityHidden(true)
    }
}

private nonisolated struct FormeFaisceau: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.minX + 92, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + 14, y: r.maxY))
            p.closeSubpath()
        }
    }
}

/// Le texte se répartit en lignes de longueur voisine, au lieu de laisser un mot tout seul.
nonisolated struct Equilibre: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let texte = subviews.first else { return .zero }
        return texte.sizeThatFits(ProposedViewSize(width: largeur(texte, proposal.width, mot: mot(subviews)), height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let texte = subviews.first else { return }
        texte.place(at: bounds.origin, proposal: ProposedViewSize(width: largeur(texte, bounds.width, mot: mot(subviews)), height: bounds.height))
        subviews.dropFirst().first?.place(at: bounds.origin, proposal: .unspecified)
    }

    /// La place du plus long mot. La même phrase, un mot par ligne, est posée cachée derrière la première.
    private func mot(_ subviews: Subviews) -> CGFloat { (subviews.dropFirst().first?.sizeThatFits(.unspecified).width ?? 0).rounded(.up) }

    /// La plus petite largeur qui ne demande pas une ligne de plus, et ne coupe aucun mot. Sans largeur offerte, celle du plus long mot.
    private func largeur(_ texte: LayoutSubview, _ offerte: CGFloat?, mot: CGFloat) -> CGFloat? {
        guard let offerte else { return mot > 0 ? mot : nil }
        guard offerte.isFinite, offerte > mot else { return offerte }
        let haut = texte.sizeThatFits(ProposedViewSize(width: offerte, height: nil)).height
        var petit = max(offerte * 0.45, mot), grand = offerte
        for _ in 0..<7 {
            let milieu = (petit + grand) / 2
            if texte.sizeThatFits(ProposedViewSize(width: milieu, height: nil)).height > haut + 0.5 { petit = milieu } else { grand = milieu }
        }
        return grand.rounded(.up)
    }
}

// MARK: Suivre le doigt

/// Regarde passer le doigt, sans jamais l'arrêter : les défilements et les boutons n'en savent rien.
struct Doigt: UIGestureRecognizerRepresentable {
    let suivre: (CGPoint?) -> Void

    func makeUIGestureRecognizer(context: Context) -> Guetteur {
        let g = Guetteur()
        g.cancelsTouchesInView = false
        g.delaysTouchesEnded = false
        g.suivre = suivre
        return g
    }

    func updateUIGestureRecognizer(_ g: Guetteur, context: Context) { g.suivre = suivre }

    final class Guetteur: UIGestureRecognizer {
        var suivre: ((CGPoint?) -> Void)?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { suivre?(touches.first?.location(in: nil)) }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { suivre?(touches.first?.location(in: nil)) }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { finir() }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { finir() }
        override func canPrevent(_ autre: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by autre: UIGestureRecognizer) -> Bool { false }

        private func finir() {
            suivre?(nil)
            state = .failed
        }
    }
}
