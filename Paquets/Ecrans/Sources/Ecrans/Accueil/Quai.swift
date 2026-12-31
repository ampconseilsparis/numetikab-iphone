import Noyau
import SwiftUI

/// Le quai : quatre pochettes d'où dépassent les papiers, et le bouton rond au milieu. Il ne quitte jamais l'écran.
struct Quai: View {
    let espace: Espace
    let m: Mesures
    /// Ce que chacun a reçu : il saute à chaque fois.
    let recus: [Sort: Int]

    var body: some View {
        ZStack(alignment: .top) {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28).fill(Color.nuitDuQuai)
                .shadow(color: Color(0x04081E).opacity(0.3), radius: 15, y: -8)
                .padding(.top, 14)
                .opacity(espace.vue == .photo ? 0 : 1)
            HStack(alignment: .top, spacing: 4) {
                tuile(.releves)
                tuile(.achats)
                BoutonRondDuQuai(espace: espace, m: m, saut: recus[.rond, default: 0]).frame(width: m.milieuDuQuai).zIndex(1)
                tuile(.documents)
                tuile(.cabinet)
            }
            .padding(.horizontal, m.bordDuQuai)
        }
        .frame(width: m.ecran.width, height: m.ecran.height - m.quai, alignment: .top)
        .offset(y: m.quai)
        .dynamicTypeSize(...(.xLarge))
        .accessibilityElement(children: .contain)
    }

    private func tuile(_ p: Pochette) -> some View {
        TuilePochette(pochette: p, manquent: espace.manquent(p), feuilles: espace.feuilles(p), ouverte: espace.pochette == p, saut: recus[.pochette(p), default: 0]) {
            espace.toucher(p)
        }
        .frame(width: m.largeurPochette)
    }
}

/// Un papier qui dépasse d'une pochette.
enum Depasse: Hashable {
    case plein
    /// Il manque : seulement son contour.
    case vide
    /// Une réponse est attendue.
    case rose
}

extension Espace {
    /// Trois papiers au plus : la part qui manque se voit d'un coup d'œil.
    func feuilles(_ p: Pochette) -> [Depasse] {
        let manquent = self.manquent(p)
        switch p {
        case .documents, .cabinet: return [manquent > 0 ? .rose : .plein, .plein]
        case .releves, .achats:
            let duMois = (mois?.fournisseurs ?? []).filter { p == .releves ? $0.nature.duMois : $0.nature.estAchat }.reduce(0) { $0 + $1.paiements.count }
            // Achats compte aussi le reste de l'année.
            let tous = p == .releves ? duMois : (bilan?.gestes ?? []).filter { $0.genre != .chiffres }.reduce(duMois) { $0 + ($1.paiements?.count ?? $1.nombre) }
            guard tous > 0 else { return [.plein, .plein, .plein] }
            let vides = min(3, Int((Double(manquent) / Double(tous) * 3).rounded(.up)))
            return Array(repeating: .plein, count: 3 - vides) + Array(repeating: .vide, count: vides)
        }
    }
}

private struct TuilePochette: View {
    let pochette: Pochette
    let manquent: Int
    let feuilles: [Depasse]
    let ouverte: Bool
    let saut: Int
    let toucher: () -> Void

    var body: some View {
        Button(action: toucher) {
            ZStack(alignment: .top) {
                papiers
                devant.padding(.top, 22)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 86, alignment: .top)
            .overlay(alignment: .topTrailing) { if manquent > 0 { nombre } }
            .contentShape(.rect)
        }
        .buttonStyle(BoutonDuQuai())
        .modifier(Saut(coups: saut))
        .offset(y: ouverte ? -8 : 0)
        .accessibilityLabel(manquent > 0 ? pochette.nom + ", " + Textes.Accueil.pastille(manquent) : pochette.nom)
        .accessibilityHint(ouverte ? Textes.Accueil.refermer : "")
        .accessibilityAddTraits(ouverte ? .isSelected : [])
    }

    private var papiers: some View {
        HStack(alignment: .top, spacing: 3) {
            ForEach(Array(feuilles.enumerated()), id: \.offset) { i, f in
                feuille(f)
                    .rotationEffect(.degrees(i.isMultiple(of: 2) ? -2.5 : 2))
                    .offset(y: i.isMultiple(of: 2) ? 0 : 2)
            }
        }
        .frame(height: 44)
        .padding(.horizontal, 8)
        .padding(.top, 6)
    }

    private func feuille(_ f: Depasse) -> some View {
        let forme = UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
        return forme.fill(f == .plein ? Color.white : f == .rose ? .rose : .white.opacity(0.16))
            .overlay { forme.strokeBorder(f == .vide ? Color.white : Color(0x141E46).opacity(0.12), lineWidth: f == .vide ? 2 : 1) }
    }

    private var devant: some View {
        VStack(spacing: 3) {
            Image(systemName: icone).font(.system(size: 21, weight: .medium)).frame(height: 25)
            Text(pochette.nom).font(.system(size: 11.6, weight: .semibold)).tracking(-0.25).lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal, 3)
        }
        .padding(.top, 5)
        .foregroundStyle(pochette.encre)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(height: 64)
        .background {
            FormePochette().fill(pochette.fond)
                .overlay { FormePochette().fill(LinearGradient(colors: [.white.opacity(0.22), .clear], startPoint: .top, endPoint: .center)) }
                .shadow(color: Color(0x08040A).opacity(0.34), radius: 7, y: 6)
        }
        .overlay { if ouverte { FormePochette().stroke(.white, lineWidth: 3).padding(1.5) } }
    }

    private var icone: String {
        switch pochette {
        case .releves: Icone.banque.rawValue
        case .achats: Icone.achats.rawValue
        case .documents: Icone.documents.rawValue
        case .cabinet: Icone.parler.rawValue
        }
    }

    private var nombre: some View {
        Text(String(manquent)).font(.system(size: 15, weight: .bold)).monospacedDigit().contentTransition(.numericText())
            .foregroundStyle(Color(0x10193A))
            .padding(.horizontal, 7)
            .frame(minWidth: 26, minHeight: 26)
            .background(.white, in: .capsule)
            .shadow(color: Color(0x08040A).opacity(0.35), radius: 4, y: 3)
            .offset(x: 4, y: 9)
    }
}

/// Une pochette reçoit un papier : elle s'enfonce, puis remonte.
private struct Saut: ViewModifier {
    let coups: Int
    @Environment(\.pose) private var pose
    @Environment(\.accessibilityReduceMotion) private var calme

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: pose || calme ? 0 : coups) { vue, y in
            vue.offset(y: y)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(7, duration: 0.15)
                CubicKeyframe(-5, duration: 0.16)
                CubicKeyframe(0, duration: 0.13)
            }
        }
    }
}

// MARK: Le bouton rond

/// Sur la photo, le déclencheur. Ailleurs, il y ramène, avec le nombre de papiers qu'il a promis de montrer.
private struct BoutonRondDuQuai: View {
    let espace: Espace
    let m: Mesures
    let saut: Int

    var body: some View {
        let photo = espace.vue == .photo, compte = photo && espace.prise.compte, promis = photo ? 0 : espace.vises.count
        Button(action: toucher) {
            ZStack {
                Circle().fill(.white).frame(width: photo ? m.bouton - 20 : m.bouton - 12)
                if photo {
                    Circle().stroke(.white.opacity(compte ? 0.35 : 1), lineWidth: 5).padding(2.5)
                    if compte { Anneau() }
                } else {
                    Image(systemName: Icone.camera.rawValue).font(.system(size: 28, weight: .medium)).foregroundStyle(Color(0x10193A)).transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .frame(width: m.bouton, height: m.bouton)
            .shadow(color: Color(0x08040A).opacity(0.3), radius: 6, y: 4)
            .overlay(alignment: .topTrailing) { if promis > 0 { nombre(promis) } }
            .contentShape(.circle)
        }
        .buttonStyle(BoutonDuQuai())
        .modifier(Saut(coups: saut))
        .disabled(photo && ![.vise, .net].contains(espace.prise.etape))
        .accessibilityLabel(photo ? Textes.Accueil.prendre : Textes.Accueil.allerPhoto)
        .accessibilityValue(promis > 0 ? Textes.Accueil.aMontrer(promis) : "")
    }

    private func toucher() {
        if espace.vue == .photo { Task { await espace.declencher() } } else { espace.aller(.photo) }
    }

    private func nombre(_ n: Int) -> some View {
        Text(String(n)).font(.system(size: 16, weight: .bold)).monospacedDigit().contentTransition(.numericText())
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .frame(minWidth: 30, minHeight: 30)
            .background(Color.rose, in: .capsule)
            .shadow(color: Color(0x08040A).opacity(0.4), radius: 4, y: 3)
            .offset(x: 2, y: -2)
            .transition(.scale)
    }
}

/// Il se remplit tant que le papier ne bouge pas. Plein, la photo part.
private struct Anneau: View {
    @Environment(\.pose) private var pose
    @State private var plein = false

    var body: some View {
        Circle().trim(from: 0, to: pose ? 0.62 : plein ? 1 : 0)
            .stroke(Color(0x38E0B8), style: StrokeStyle(lineWidth: 5, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .padding(2.5)
            .onAppear { withAnimation(.linear(duration: DeclicSeul.compte)) { plein = true } }
            .accessibilityHidden(true)
    }
}
