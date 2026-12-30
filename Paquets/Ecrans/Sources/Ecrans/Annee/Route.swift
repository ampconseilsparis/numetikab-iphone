import Noyau
import Robot
import SwiftUI

/// La route de l'année : le petit robot roule jusqu'au dernier papier arrivé.
struct Route: View {
    let bilan: BilanEnCours
    @State private var roule = false

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(Array(bilan.route.enumerated()), id: \.offset) { i, tr in
                        Self.couleur(tr.genre)
                            .frame(width: max(0, (tr.fin - tr.debut) * g.size.width - (tr.genre == .reste ? 2 : 0)))
                            .padding(.leading, tr.genre == .reste ? 2 : 0)
                    }
                    Spacer(minLength: 0)
                }
                .frame(width: g.size.width, height: 8)
                .background(Color(0xDCE3F2))
                .clipShape(.capsule)
                .offset(y: 36)
                PetitRobot(roule: roule).offset(x: min(g.size.width - 48, max(0, bilan.avancee * g.size.width - 24)), y: -1)
            }
        }
        .frame(height: 45)
        .onChange(of: bilan.avancee) {
            roule = true
            Task {
                try? await Task.sleep(for: .seconds(1.1))
                roule = false
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Textes.Bilan.dit(bilan.annee, bilan.pourcentage))
    }

    private static func couleur(_ g: BilanEnCours.Troncon.Genre) -> Color {
        switch g {
        case .la: .vert
        case .demande: Color(0xA5E3DA)
        case .prochain: Color(0xFFD84A)
        case .reste: Color(0xCFD8EC)
        }
    }
}

/// Sur la première page : où en est le bilan, et par où continuer.
struct CarteBilan: View {
    let bilan: BilanEnCours
    let ouvrir: () -> Void

    var body: some View {
        Button(action: ouvrir) {
            Carte {
                VStack(alignment: .leading, spacing: 9) {
                    Route(bilan: bilan)
                    HStack {
                        Text(Textes.Bilan.titre(bilan.annee)).texte(16.5, .semibold, .encre)
                        Spacer(minLength: 8)
                        Text(Textes.Bilan.pret(bilan.pourcentage)).texte(15, .semibold, .vertFonce).monospacedDigit().contentTransition(.numericText())
                        Chevron()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 13)
            }
        }
        .buttonStyle(BoutonDoux())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Textes.Bilan.dit(bilan.annee, bilan.pourcentage))
        .accessibilityAddTraits(.isButton)
    }
}

/// Une carte entière qui se touche.
struct BoutonDoux: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.enfonce(configuration.isPressed) }
}
