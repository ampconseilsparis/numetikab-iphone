import SwiftUI

/// Le petit robot sur roues : il avance le long d'un trajet et montre où on en est.
public struct PetitRobot: View {
    /// Les roues tournent, le corps tressaute.
    let roule: Bool

    @Environment(\.accessibilityReduceMotion) private var calme
    @Environment(\.pose) private var pose

    public static let taille = CGSize(width: 48, height: 40)

    public init(roule: Bool = false) { self.roule = roule }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !roule || calme || pose)) { instant in
            let t = roule && !calme && !pose ? instant.date.timeIntervalSinceReferenceDate : 0
            Canvas { g, taille in
                g.scaleBy(x: taille.width / Self.taille.width, y: taille.height / Self.taille.height)
                Self.dessiner(&g, tour: t * 9, saut: abs(sin(t * 14)) * -0.7)
            }
        }
        .frame(width: Self.taille.width, height: Self.taille.height)
        .accessibilityHidden(true)
    }

    private static func dessiner(_ g: inout GraphicsContext, tour: Double, saut: Double) {
        for x in [15.0, 33] {
            g.fill(rond(x, 35, 4.4), with: .color(Lueur.nuit))
            // Un repère sur le moyeu : on voit la roue tourner.
            g.fill(rond(x + cos(tour) * 1.1, 35 + sin(tour) * 1.1, 1.4), with: .color(Lueur.moyeu))
        }
        g.translateBy(x: 0, y: saut)
        var tige = Path()
        tige.move(to: CGPoint(x: 24, y: 9))
        tige.addLine(to: CGPoint(x: 24, y: 4))
        g.stroke(tige, with: .color(Lueur.acier), lineWidth: 1.8)
        g.fill(rond(24, 3, 2.7), with: .color(Lueur.vert))
        for x in [0.8, 41.2] {
            g.fill(Path(roundedRect: CGRect(x: x, y: 14.5, width: 6, height: 11), cornerRadius: 3), with: .color(Lueur.acier))
        }
        let caisse = Path(roundedRect: CGRect(x: 4.6, y: 8, width: 38.8, height: 25), cornerRadius: 9.5)
        g.fill(caisse, with: .linearGradient(Lueur.caisse, startPoint: CGPoint(x: 0, y: 8), endPoint: CGPoint(x: 0, y: 33)))
        g.stroke(caisse, with: .color(Lueur.acier), lineWidth: 0.8)
        g.fill(Path(roundedRect: CGRect(x: 9, y: 12, width: 30, height: 17), cornerRadius: 6.5), with: .color(Lueur.ecran))
        for x in [15.6, 28] {
            g.fill(Path(roundedRect: CGRect(x: x, y: 17, width: 4.4, height: 7), cornerRadius: 1.4), with: .color(Lueur.menthe))
        }
    }

    private static func rond(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }
}
