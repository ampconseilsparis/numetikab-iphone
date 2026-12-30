import Noyau
import Robot
import SwiftUI

// MARK: Une carte et ses lignes

/// Un bloc blanc, posé sur la feuille.
struct Carte<Contenu: View>: View {
    @ViewBuilder let contenu: Contenu

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { contenu }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white)
            .clipShape(.rect(cornerRadius: 20))
            .background {
                RoundedRectangle(cornerRadius: 20).fill(.white)
                    .shadow(color: Color(0x14235A).opacity(0.13), radius: 13, y: 12)
                    .overlay { RoundedRectangle(cornerRadius: 20).stroke(Color.marine.opacity(0.05), lineWidth: 1) }
            }
    }
}

/// Le trait entre deux lignes d'une carte.
struct Trait: View {
    var body: some View { Color.trait.frame(height: 1) }
}

/// Des lignes séparées par un trait.
struct Lignes<Element: Identifiable, Ligne: View>: View {
    let elements: [Element]
    @ViewBuilder let ligne: (Element) -> Ligne

    init(_ elements: [Element], @ViewBuilder ligne: @escaping (Element) -> Ligne) {
        self.elements = elements
        self.ligne = ligne
    }

    var body: some View {
        Carte {
            ForEach(elements) { e in
                if e.id != elements.first?.id { Trait() }
                ligne(e)
            }
        }
    }
}

/// Le titre d'un groupe : « Aujourd'hui », « Toujours prêts ».
struct TitreGroupe: View {
    let texte: String
    init(_ texte: String) { self.texte = texte }

    var body: some View {
        Text(texte).texte(14.5, .semibold, .encre)
            .padding(.leading, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Le nom et le montant : côte à côte, ou l'un sous l'autre quand le texte est très grand.
struct DeuxBouts<Gauche: View, Droite: View>: View {
    var espace: CGFloat = 10
    @ViewBuilder let gauche: Gauche
    @ViewBuilder let droite: Droite
    @Environment(\.dynamicTypeSize) private var taille

    var body: some View {
        let mise = taille.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: espace))
        mise {
            gauche.frame(maxWidth: .infinity, alignment: .leading)
            droite
        }
    }
}

struct NomEtSous: View {
    let nom: String
    let sous: String
    var couleur = Color.gris

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(Typo.afficher(nom)).texte(16.5, .semibold, .encre)
            if !sous.isEmpty { Text(Typo.afficher(sous)).texte(14, .regular, couleur) }
        }
        .multilineTextAlignment(.leading)
    }
}

struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.chevron).accessibilityHidden(true)
    }
}

/// Une pastille ronde et claire, avec une icône au trait.
struct Pastille: View {
    let icone: String
    var cote: CGFloat = 46
    var fond = Color(0xE9EEFA)
    var encre = Color.lien

    var body: some View {
        Image(systemName: icone)
            .font(.system(size: cote * 0.43, weight: .medium))
            .foregroundStyle(encre)
            .frame(width: cote, height: cote)
            .background(fond, in: .rect(cornerRadius: cote * 0.33))
            .accessibilityHidden(true)
    }
}

/// L'icône de l'application, telle qu'il la trouvera dans « Partager ».
struct IconeNumetiKab: View {
    let cote: CGFloat

    var body: some View {
        PetitRobot()
            .scaleEffect(cote * 0.7 / PetitRobot.taille.width)
            .frame(width: cote, height: cote)
            .background { RadialGradient(colors: [Color(0x2B63B4), Color(0x17386F), .nuit], center: UnitPoint(x: 0.5, y: 0.46), startRadius: 0, endRadius: cote * 0.72) }
            .clipShape(.rect(cornerRadius: cote * 0.23))
            .accessibilityHidden(true)
    }
}

/// Un point qui dit « c'est bon », avec son halo.
struct PointVert: View {
    var body: some View {
        Circle().fill(Color.vert).frame(width: 10, height: 10).padding(4).background(Color.vertPale, in: .circle).accessibilityHidden(true)
    }
}

// MARK: Le ticket

/// Un ticket au bas dentelé, ou une feuille au coin coupé.
nonisolated struct Ticket: Shape {
    var releve = false

    func path(in r: CGRect) -> Path {
        var p = Path()
        let coin: CGFloat = 3
        if releve {
            let coupe = r.width * 0.3
            p.move(to: CGPoint(x: r.minX + coin, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - coupe, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY + coupe))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - coin))
            p.addQuadCurve(to: CGPoint(x: r.maxX - coin, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + coin, y: r.maxY))
            p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - coin), control: CGPoint(x: r.minX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.minY + coin))
            p.addQuadCurve(to: CGPoint(x: r.minX + coin, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        } else {
            let dents = 4, pas = r.width / CGFloat(dents * 2), haut: CGFloat = r.height * 0.09
            p.move(to: CGPoint(x: r.minX + coin, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - coin, y: r.minY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + coin), control: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            for i in 1...(dents * 2) {
                p.addLine(to: CGPoint(x: r.maxX - pas * CGFloat(i), y: i.isMultiple(of: 2) ? r.maxY : r.maxY - haut))
            }
            p.addLine(to: CGPoint(x: r.minX, y: r.minY + coin))
            p.addQuadCurve(to: CGPoint(x: r.minX + coin, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        }
        p.closeSubpath()
        return p
    }
}

struct IconePapier: View {
    enum Genre: Hashable {
        /// En pointillés, avec le nombre qui manque.
        case manque(Int)
        /// Reçu : le cabinet s'en occupe.
        case recu
        /// Rapproché de son paiement.
        case fini
        /// Réglé sans papier.
        case explique
    }

    let genre: Genre
    var releve = false

    var body: some View {
        let forme = Ticket(releve: releve)
        ZStack {
            switch genre {
            case .manque(let n):
                forme.stroke(Color(0x7F91BC), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2.6]))
                Text(String(n)).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(0x3F4F78)).offset(y: -1)
            case .recu:
                forme.fill(Color.violetPale)
                forme.stroke(Color.violet, lineWidth: 1.5)
                VStack(alignment: .leading, spacing: 4) {
                    Capsule().frame(width: 11, height: 1.8)
                    Capsule().frame(width: 7, height: 1.8)
                }
                .foregroundStyle(Color.violetFonce)
            case .fini:
                forme.fill(Color(0xE6FAF6))
                forme.stroke(Color.vert, lineWidth: 1.5)
                Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.vertFonce)
            case .explique:
                forme.fill(Color.fond)
                forme.stroke(Color(0xA9B6D2), lineWidth: 1.5)
                Capsule().frame(width: 10, height: 1.8).foregroundStyle(Color(0x3F4F78))
            }
        }
        .frame(width: 26, height: 34)
        .padding(1.5)
        .accessibilityHidden(true)
    }
}

// MARK: Choisir

/// Deux moitiés, un curseur qui glisse.
struct ChoixADeux<Valeur: Hashable>: View {
    let choix: [(Valeur, String)]
    @Binding var valeur: Valeur
    @Namespace private var espace

    init(_ choix: [(Valeur, String)], _ valeur: Binding<Valeur>) {
        self.choix = choix
        _valeur = valeur
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(choix, id: \.0) { v, nom in
                let la = v == valeur
                Button {
                    withAnimation(.bref) { valeur = v }
                } label: {
                    Text(nom).texte(15, .semibold, la ? .encre : Color(0x3F4F78))
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background {
                            if la {
                                RoundedRectangle(cornerRadius: 12).fill(.white)
                                    .shadow(color: Color(0x14235A).opacity(0.22), radius: 3, y: 1)
                                    .matchedGeometryEffect(id: "curseur", in: espace)
                            }
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(la ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Color.bleuVoile, in: .rect(cornerRadius: 15))
    }
}

/// Un rond à cocher et sa phrase.
struct Rond: View {
    let texte: String
    let coche: Bool
    let toucher: () -> Void
    @Environment(\.serre) private var serre

    var body: some View {
        Button(action: toucher) {
            HStack(spacing: 13) {
                Circle().strokeBorder(coche ? Color.marine : Color(0xA9B6D2), lineWidth: coche ? 7.5 : 2).frame(width: 24, height: 24)
                Text(texte).texte(16, .medium, .encre).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .frame(minHeight: serre ? 42 : 50)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(coche ? .isSelected : [])
    }
}

// MARK: Prévenir

/// Ce qu'on perd en passant outre, ligne par ligne.
struct Avertissement: View {
    let alertes: [Alerte]

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(alertes) { a in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: a.genre == .perte ? "exclamationmark.triangle" : "checkmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(a.genre == .perte ? Color.ambre : .vertFonce)
                        .frame(width: 20)
                        .accessibilityHidden(true)
                    Text(Typo.afficher(a.texte)).texte(15, a.id == alertes.first?.id ? .semibold : .medium, .encre)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ambrePale, in: .rect(cornerRadius: 16))
    }
}

// MARK: Le trajet d'un papier

/// Reçue, rangée, saisie, rapprochée : le petit robot se tient sur la dernière étape franchie.
struct Trajet: View {
    struct Pas: Identifiable {
        let id: Int
        let nom: String
        let sous: String
    }

    let pas: [Pas]
    /// Combien d'étapes sont franchies.
    let faits: Int
    @State private var roule = false

    var body: some View {
        VStack(spacing: 2) {
            route.frame(height: 57)
            noms.dynamicTypeSize(...(.xxxLarge))
        }
        .onChange(of: faits) {
            roule = true
            Task {
                try? await Task.sleep(for: .seconds(1.1))
                roule = false
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pas.filter { $0.id < faits }.map { $0.nom + " " + $0.sous }.joined(separator: ", "))
        .accessibilityValue(Etape(rawValue: faits).map { Textes.Envoi.trajet($0, sur: pas.count) } ?? "")
    }

    private var route: some View {
        GeometryReader { g in
            let bord = g.size.width / CGFloat(pas.count * 2), long = g.size.width - bord * 2
            let part = CGFloat(max(0, faits - 1)) / CGFloat(max(1, pas.count - 1))
            ZStack(alignment: .topLeading) {
                Color(0xDCE3F2).frame(width: long, height: 3).offset(x: bord, y: 44)
                Color.vert.frame(width: long * part, height: 3).offset(x: bord, y: 44)
                ForEach(pas) { p in
                    let fait = p.id < faits
                    ZStack {
                        Circle().fill(fait ? Color.vertFonce : .white)
                        if fait {
                            Image(systemName: "checkmark").font(.system(size: 9.5, weight: .bold)).foregroundStyle(.white)
                        } else {
                            Circle().strokeBorder(Color.bordure, lineWidth: 3)
                        }
                    }
                    .frame(width: 19, height: 19)
                    .offset(x: bord + long * CGFloat(p.id) / CGFloat(max(1, pas.count - 1)) - 9.5, y: 36)
                }
                PetitRobot(roule: roule)
                    .anchorPreference(key: Reperes.self, value: .bounds) { [.robot: $0] }
                    .offset(x: bord + long * part - 24, y: -1)
            }
        }
        .animation(.route, value: faits)
    }

    private var noms: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(pas) { p in
                VStack(spacing: 1) {
                    Text(p.nom).texte(14.5, p.id < faits ? .semibold : .medium, p.id < faits ? .encre : .encreDouce).lineLimit(1).minimumScaleFactor(0.7)
                    Text(p.sous).texte(12.5, .regular, .gris).lineLimit(2).minimumScaleFactor(0.8)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// Où est la lampe, où est le petit robot : le papier va de l'une à l'autre.
nonisolated struct Reperes: PreferenceKey {
    nonisolated enum Ou: Hashable { case lampe, robot }

    static var defaultValue: [Ou: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [Ou: Anchor<CGRect>], nextValue: () -> [Ou: Anchor<CGRect>]) { value.merge(nextValue()) { $1 } }
}
