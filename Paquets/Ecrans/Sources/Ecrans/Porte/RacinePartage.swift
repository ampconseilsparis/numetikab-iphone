import Noyau
import Robot
import SwiftUI

/// La petite fenêtre qui s'ouvre par « Partager », puis NumetiKab. Rien à choisir : le robot prend, ça part, et elle se referme.
public struct RacinePartage: View {
    /// Posé avant le premier dessin : la fenêtre s'ouvre sur la nuit, jamais sur du blanc.
    public static let fond = UIColor(Color.nuit)
    private let colis: Colis

    public init(_ colis: Colis) { self.colis = colis }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            FondNuit()
            Faisceau().padding(.leading, 48).padding(.top, 142)
            VStack(spacing: 0) {
                haut
                place
                Group {
                    if colis.etat == .explique { explication } else { trajet }
                }
                .layoutPriority(1)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlayPreferenceValue(Reperes.self) { ou in
            GeometryReader { g in pages(g, ou) }
        }
        .contentShape(.rect)
        // Pressé ? Un geste la referme : ce qui est pris est pris.
        .onTapGesture { if colis.etat != .explique { colis.toucher() } }
        .environment(\.pose, colis.fige)
        .sensoryFeedback(.success, trigger: colis.reussites)
        .preferredColorScheme(.light)
    }

    private var haut: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(Textes.application).texte(16.5, .semibold, .ciel).lineLimit(1)
                Spacer(minLength: 8)
                if colis.annulable {
                    Button(action: colis.annuler) {
                        Text(Textes.annuler).texte(16, .medium, .brume).padding(.horizontal, 6).frame(minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(minHeight: 44)
            .padding(.leading, 22)
            .padding(.trailing, 14)
            HStack(spacing: 15) {
                Tete(colis.parole.visage).frame(width: 142)
                Dit(parole: colis.parole, vite: colis.fige).padding(.top, 12)
            }
            .padding(.leading, 16)
            .padding(.trailing, 14)
        }
        .padding(.top, 10)
        .dynamicTypeSize(...(.accessibility1))
    }

    /// La place des pages, sous la lampe. Sur un petit iPhone, elles rapetissent au lieu de passer sous le panneau.
    private var place: some View {
        let page = FeuilletVue.grand
        return Color.clear
            .aspectRatio(page.width / page.height, contentMode: .fit)
            .frame(maxWidth: page.width, maxHeight: page.height)
            .anchorPreference(key: Reperes.self, value: .bounds) { [.lampe: $0] }
            .padding(.top, 27)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// De l'iPhone au cabinet. Il n'y a rien à toucher.
    private var trajet: some View {
        Trajet(pas: [
            Trajet.Pas(id: 0, nom: Textes.Partage.iphone, sous: colis.pris > 1 ? Textes.Partage.combien(colis.pris) : ""),
            Trajet.Pas(id: 1, nom: Textes.Partage.cabinet, sous: colis.ici?.nom ?? ""),
        ], faits: colis.etat == .parti ? 2 : 1, avance: enChemin ? 0.8 : nil, lent: enChemin)
        .padding(.horizontal, 20)
        .padding(.top, 42)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity)
        .background { FondPanneau() }
    }

    /// Le cabinet n'a pas encore répondu. S'il ne répond pas, le petit robot revient à l'iPhone avec ses pages.
    private var enChemin: Bool { colis.roule && [.arrive, .enRoute].contains(colis.etat) }

    private var explication: some View {
        PanneauBas {
            VStack(alignment: .leading, spacing: 5) {
                if let (titre, suite) = colis.pourquoi {
                    TitrePanneau(titre)
                    dire(suite)
                }
                if colis.ici == nil, colis.pris > 0 { dire(Textes.Partage.pasEntre(colis.pris)) }
            }
        } boutons: {
            Button(Textes.fermer, action: colis.toucher).buttonStyle(BoutonPrincipal())
        }
    }

    private func dire(_ texte: String) -> some View { Text(texte).texte(15.5, .regular, .encreDouce).lineSpacing(2) }

    /// Une seule pile, sous la lampe puis sur le petit robot : elle descend, et elle part avec lui.
    @ViewBuilder private func pages(_ g: GeometryProxy, _ ou: [Reperes.Ou: Anchor<CGRect>]) -> some View {
        if let lampe = ou[.lampe].map({ g[$0] }) {
            let robot = colis.charge ? ou[.robot].map { g[$0] } : nil
            let echelle = max(0.01, (robot == nil ? lampe.height : 34) / FeuilletVue.grand.height)
            Tas(pages: colis.pages, filet: robot == nil ? 0 : 1 / echelle)
                .scaleEffect(echelle)
                .position(x: robot?.midX ?? lampe.midX, y: robot.map { $0.minY - 8 } ?? lampe.midY)
                .allowsHitTesting(false)
        }
    }
}

/// Les pages posées l'une sur l'autre. Trois se voient, les autres sont dessous.
private struct Tas: View {
    let pages: [Colis.Page]
    /// Sur le panneau blanc, un filet dessine leur bord.
    let filet: CGFloat
    private static let angles = [0.0, 5, -4]

    var body: some View {
        ZStack {
            ForEach(pages.reversed()) { p in
                PagePosee(page: p, filet: filet)
                    .rotationEffect(.degrees(Self.angles[p.id % Self.angles.count]))
                    .transition(.offset(y: -34).combined(with: .opacity))
            }
        }
        .frame(width: FeuilletVue.grand.width, height: FeuilletVue.grand.height)
    }
}

/// La page telle que l'iPhone la montre, ou une feuille à son nom.
private struct PagePosee: View {
    let page: Colis.Page
    let filet: CGFloat

    var body: some View {
        Group {
            if let image = page.image {
                Image(uiImage: image).resizable().scaledToFit()
                    .background(.white)
                    .clipShape(.rect(cornerRadius: 3))
                    .shadow(color: .black.opacity(0.42), radius: 16, y: 12)
            } else {
                FeuilletVue(feuillet: Feuillet(titre: page.nom, sous: "", pied: []))
            }
        }
        .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(Color.chevron, lineWidth: max(1, filet)).opacity(filet > 0 ? 1 : 0) }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(page.nom)
    }
}
