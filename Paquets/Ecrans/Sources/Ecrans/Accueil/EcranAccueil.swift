import Noyau
import Robot
import SwiftUI

/// L'accueil : l'appareil photo, la carte à faire au-dessus du quai, et les quatre pochettes toujours en bas.
struct EcranAccueil: View {
    let espace: Espace
    /// Pendant qu'il écrit, le quai laisse sa place au clavier.
    let clavier: Bool
    /// Combien de fois chaque pochette, et le bouton rond, ont reçu quelque chose.
    @State private var recus: [Sort: Int] = [:]
    @Environment(\.dynamicTypeSize) private var taille

    var body: some View {
        GeometryReader { g in
            let m = Mesures(g, grandTexte: taille.isAccessibilitySize)
            etages(m)
                .frame(width: m.ecran.width, height: m.ecran.height)
                .ignoresSafeArea()
        }
        .accessibilityHidden(espace.prise.etape.demande)
        .overlay { Questions(espace: espace) }
        .onChange(of: espace.partance?.id) { sauter() }
        .onChange(of: espace.jeu.isEmpty) { sortirDesCartes() }
    }

    private func etages(_ m: Mesures) -> some View {
        ZStack(alignment: .topLeading) {
            FondPhoto(espace: espace, m: m).accessibilityHidden(espace.vue != .photo)
            teinte
            if espace.vue == .photo, espace.prise.etape == .coupe { PanneauCoupe(espace: espace, m: m).transition(.opacity) }
            EnTeteAccueil(espace: espace, m: m)
                // Une question a son propre petit robot, en tête du panneau.
                .opacity(espace.pochette == nil && !espace.prise.etape.demande ? 1 : 0)
                .accessibilityHidden(espace.pochette != nil)
            JeuDeCartes(espace: espace, m: m) { recevoir($0) }
                .allowsHitTesting(espace.pochette == nil)
                .accessibilityHidden(espace.pochette != nil)
            ouverte(m)
            if !clavier { Quai(espace: espace, m: m, recus: recus).transition(.offset(y: 130)) }
            PastilleDepart(espace: espace, m: m)
            if let envol = espace.envol, !espace.fige { Vol(espace: espace, envol: envol, m: m) { recevoir(.pochette($0)) }.id(envol.id) }
        }
    }

    /// La couleur de la carte, derrière le jeu. Derrière une pochette, la photo s'assombrit.
    private var teinte: some View {
        ZStack {
            Color.black.opacity(espace.pochette == nil ? 0 : 0.6)
            (espace.jeu.first?.habit.fond ?? .nuitDuQuai).opacity(espace.vue == .cartes ? 1 : 0)
        }
        .allowsHitTesting(espace.vue == .cartes)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func ouverte(_ m: Mesures) -> some View {
        if let p = espace.pochette {
            PochetteDepliee(espace: espace, pochette: p, m: m)
                .modifier(Decoupe(place: m.pochette, ouverte: true))
                .id(p)
                .transition(espace.fige ? AnyTransition.identity : AnyTransition.pochette(depuis: m.tuile(p), m))
        }
    }

    // MARK: Ce qui arrive

    private func recevoir(_ ou: Sort) { recus[ou, default: 0] += 1 }

    /// Un papier choisi depuis une pochette s'y range sans voler : elle saute quand même.
    private func sauter() {
        if let p = espace.partance, espace.envol == nil { recevoir(.pochette(p.ou)) }
    }

    /// La dernière carte est faite : il retrouve l'appareil photo, et le mois complet.
    private func sortirDesCartes() {
        if espace.vue == .cartes, espace.etat == .pret, espace.jeu.isEmpty { espace.aller(.photo) }
    }
}

// MARK: Une pochette ouverte

/// La couleur de la pochette, et ce qu'elle contient. Sa forme grandit depuis sa place dans le quai.
private struct PochetteDepliee: View {
    let espace: Espace
    let pochette: Pochette
    let m: Mesures
    @State private var la = false
    @Environment(\.pose) private var pose

    var body: some View {
        ZStack(alignment: .top) {
            pochette.fond
            LinearGradient(colors: [.white.opacity(0.12), .clear], startPoint: .top, endPoint: .bottom).frame(height: 110)
            PochetteOuverte(espace: espace, pochette: pochette)
                .frame(width: m.ecran.width, height: max(0, m.dedans), alignment: .top)
                .clipped()
                .opacity(la || pose ? 1 : 0)
                .offset(y: la || pose ? 0 : 26)
        }
        .frame(width: m.pochette.width, height: m.pochette.height, alignment: .top)
        .contentShape(.rect)
        .offset(y: m.pochette.minY)
        .onAppear { withAnimation(pose ? nil : .easeOut(duration: 0.34).delay(0.11)) { la = true } }
        .accessibilityAction(.escape) { espace.toucher(pochette) }
    }
}

/// Ce qui se voit d'une pochette : sa petite forme dans le quai, ou toute sa page.
private struct Decoupe: ViewModifier {
    let place: CGRect
    let ouverte: Bool

    func body(content: Content) -> some View {
        content.mask(alignment: .topLeading) {
            FormePochette(coins: ouverte ? 30 : 17, encoche: ouverte ? 24 : 12, dessus: ouverte ? 7 : 5, pied: ouverte ? 0 : 17)
                .frame(width: place.width, height: place.height)
                .offset(x: place.minX, y: place.minY)
        }
    }
}

private extension AnyTransition {
    static func pochette(depuis tuile: CGRect, _ m: Mesures) -> AnyTransition {
        let t = AnyTransition.modifier(active: Decoupe(place: tuile, ouverte: false), identity: Decoupe(place: m.pochette, ouverte: true))
        return .asymmetric(
            insertion: t.animation(.timingCurve(0.2, 0.9, 0.2, 1, duration: 0.43)),
            removal: t.animation(.timingCurve(0.4, 0, 0.6, 1, duration: 0.3))
        )
    }
}
