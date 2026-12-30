import Noyau
import SwiftUI

/// La tête du robot. Son écran parle avec des diodes, son antenne dit s'il reste quelque chose à faire.
public struct Tete: View {
    public enum Antenne: Hashable, Sendable {
        /// Rien à faire.
        case verte
        /// Il attend quelque chose.
        case jaune
    }

    let visage: Visage
    let antenne: Antenne
    let regard: Regard

    @State private var depuis = Date.now
    @State private var cligne = false
    @Environment(\.accessibilityReduceMotion) private var calme
    @Environment(\.pose) private var pose

    public init(_ visage: Visage, antenne: Antenne = .verte, regard: Regard = .droit) {
        self.visage = visage
        self.antenne = antenne
        self.regard = regard
    }

    private var immobile: Bool { calme || pose }

    public var body: some View {
        ZStack {
            Coque(antenne: antenne)
            TimelineView(.animation(minimumInterval: Visage.cadence, paused: immobile || !visage.bouge)) { instant in
                Diodes(visage.diodes(temps: immobile ? Visage.pose : instant.date.timeIntervalSince(depuis), regard: immobile ? .droit : regard, cligne: cligne))
            }
        }
        .aspectRatio(Coque.taille.width / Coque.taille.height, contentMode: .fit)
        .onChange(of: visage) { depuis = .now }
        .task(id: immobile) {
            guard !immobile else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(.random(in: 2.8...5.4)))
                cligne = true
                try? await Task.sleep(for: .milliseconds(130))
                cligne = false
            }
        }
        .accessibilityHidden(true)
    }
}

nonisolated extension EnvironmentValues {
    /// Tout se tient immobile, au même instant : pour les photos des écrans.
    @Entry public var pose = false
}

/// Le casque : tout ce qui ne change jamais, sauf la couleur de l'antenne.
private struct Coque: View {
    /// Le cadre du dessin. L'antenne monte jusqu'à 20 au-dessus de zéro.
    static let taille = CGSize(width: 480, height: 300)
    private static let ciel = 20.0

    static func cadrer(_ g: inout GraphicsContext, _ taille: CGSize) {
        g.scaleBy(x: taille.width / Self.taille.width, y: taille.height / Self.taille.height)
        g.translateBy(x: 0, y: ciel)
    }

    let antenne: Tete.Antenne

    var body: some View {
        Canvas { g, taille in
            Self.cadrer(&g, taille)
            let couleur = antenne == .verte ? Lueur.menthe : Lueur.jaune
            var tige = Path()
            tige.move(to: CGPoint(x: 240, y: 48))
            tige.addLine(to: CGPoint(x: 240, y: 22))
            g.stroke(tige, with: .color(Lueur.tige), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            g.fill(Path(ellipseIn: CGRect(x: 206, y: -20, width: 68, height: 68)), with: .color(couleur.opacity(0.22)))
            g.fill(Path(ellipseIn: CGRect(x: 225, y: -1, width: 30, height: 30)), with: .color(couleur))
            for x in [4.0, 434] {
                let oreille = CGRect(x: x, y: 116, width: 42, height: 84)
                g.fill(Path(roundedRect: oreille, cornerRadius: 18), with: .linearGradient(Lueur.oreille, startPoint: CGPoint(x: x, y: 116), endPoint: CGPoint(x: x, y: 200)))
            }
            let coque = CGRect(x: 28, y: 42, width: 424, height: 236)
            g.fill(Path(roundedRect: coque, cornerRadius: 74), with: .linearGradient(Lueur.coque, startPoint: CGPoint(x: 0, y: 42), endPoint: CGPoint(x: 0, y: 278)))
            g.fill(Path(roundedRect: CGRect(x: 56, y: 68, width: 368, height: 180), cornerRadius: 50), with: .color(Lueur.ecran))
        }
        .animation(.easeInOut(duration: 0.3), value: antenne)
    }
}

/// Les diodes allumées : un halo large et pâle, puis le point.
private struct Diodes: View {
    let diodes: [Diode]
    init(_ diodes: [Diode]) { self.diodes = diodes }

    var body: some View {
        Canvas { g, taille in
            Coque.cadrer(&g, taille)
            for (rayon, force) in [(7.0, 0.2), (3.0, 1.0)] {
                var points = Path()
                for d in diodes {
                    points.addEllipse(in: CGRect(x: 72 + Double(d.x) * 7 - rayon, y: 86 + Double(d.y) * 7 - rayon, width: rayon * 2, height: rayon * 2))
                }
                g.fill(points, with: .color(Lueur.menthe.opacity(force)))
            }
        }
    }
}

enum Lueur {
    static let menthe = Color(red: 0x5E / 255, green: 0xEA / 255, blue: 0xD4 / 255)
    static let jaune = Color(red: 1, green: 0xE4 / 255, blue: 0x5C / 255)
    static let tige = Color(red: 0x9D / 255, green: 0xB2 / 255, blue: 0xDA / 255)
    static let ecran = Color(red: 0x06 / 255, green: 0x11 / 255, blue: 0x26 / 255)
    static let nuit = Color(red: 0x12 / 255, green: 0x2A / 255, blue: 0x4D / 255)
    static let acier = Color(red: 0x8F / 255, green: 0xA6 / 255, blue: 0xD6 / 255)
    static let moyeu = Color(red: 0xA9 / 255, green: 0xBC / 255, blue: 0xE2 / 255)
    static let vert = Color(red: 0x16 / 255, green: 0xB7 / 255, blue: 0xA7 / 255)
    static let coque = Gradient(stops: [
        .init(color: .white, location: 0),
        .init(color: Color(red: 0xE4 / 255, green: 0xEC / 255, blue: 0xFB / 255), location: 0.55),
        .init(color: moyeu, location: 1),
    ])
    static let oreille = Gradient(colors: [Color(red: 0xC6 / 255, green: 0xD5 / 255, blue: 0xF2 / 255), Color(red: 0x7F / 255, green: 0x97 / 255, blue: 0xC9 / 255)])
    static let caisse = Gradient(colors: [.white, Color(red: 0xBF / 255, green: 0xCD / 255, blue: 0xEB / 255)])
}
