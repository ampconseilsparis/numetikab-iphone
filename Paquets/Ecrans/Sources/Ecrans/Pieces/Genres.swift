import Noyau
import SwiftUI

/// Ce qu'est un papier, reconnu d'un coup d'œil : un dessin et une couleur, les mêmes partout. L'état, lui, se lit en toutes lettres.
enum Genre: String, Hashable, CaseIterable {
    case banque, caisse, achat, vente, echeance, equipe, deja, societe, document, courrier

    init(_ nature: Nature) {
        self = switch nature {
        case .releve: .banque
        case .ticketZ: .caisse
        case .facture, .ticket, .ticketCarte, .devis: .achat
        case .document: .document
        case .courrier: .courrier
        }
    }

    init(_ p: Papier) { self = p.nature == .facture && p.sens == .vente ? .vente : Genre(p.nature) }

    var couleur: Color {
        switch self {
        case .banque: Color(0x2F6BEB)
        case .caisse: Color(0xD94A40)
        case .achat: Color(0x6B5CE7)
        case .vente: Color(0x178A5B)
        case .echeance: Color(0xB87300)
        case .equipe: Color(0xC2419A)
        case .deja: Color(0x0E877C)
        case .societe: .marine
        case .document, .courrier: Color(0x64748B)
        }
    }

    /// La caisse enregistreuse n'existe pas chez Apple : elle est dessinée ici.
    var icone: String? {
        switch self {
        case .banque: "building.columns.fill"
        case .caisse: nil
        case .achat: "doc.text.fill"
        case .vente: "banknote.fill"
        case .echeance: "calendar"
        case .equipe: "person.2.fill"
        case .deja: "checkmark"
        case .societe: "building.2.fill"
        case .document: "folder.fill"
        case .courrier: "envelope.fill"
        }
    }
}

/// La pastille pleine d'un genre de papier. Les pastilles pâles, elles, mènent à un réglage ou à une action.
struct PastilleGenre: View {
    let genre: Genre
    var cote: CGFloat = 42

    init(_ genre: Genre, cote: CGFloat = 42) {
        self.genre = genre
        self.cote = cote
    }

    var body: some View {
        ZStack {
            if let icone = genre.icone {
                Image(systemName: icone).font(.system(size: cote * 0.42, weight: .semibold))
            } else {
                CaisseEnregistreuse().fill(style: FillStyle(eoFill: true)).frame(width: cote * 0.56, height: cote * 0.56)
            }
        }
        .foregroundStyle(.white)
        .frame(width: cote, height: cote)
        .background(genre.couleur, in: .rect(cornerRadius: cote * 0.3))
        .accessibilityHidden(true)
    }
}

/// L'afficheur, le corps et ses touches, le tiroir et sa fente. Les touches sont des trous.
nonisolated struct CaisseEnregistreuse: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.addRoundedRect(in: CGRect(x: 11.5, y: 2.5, width: 8, height: 5), cornerSize: CGSize(width: 1, height: 1))
        p.addRect(CGRect(x: 14.6, y: 7.5, width: 1.9, height: 1.7))
        p.move(to: CGPoint(x: 5.3, y: 9.1))
        p.addLine(to: CGPoint(x: 18.7, y: 9.1))
        p.addQuadCurve(to: CGPoint(x: 19.9, y: 10.1), control: CGPoint(x: 19.8, y: 9.1))
        p.addLine(to: CGPoint(x: 21, y: 16.2))
        p.addLine(to: CGPoint(x: 3, y: 16.2))
        p.addLine(to: CGPoint(x: 4.1, y: 10.1))
        p.addQuadCurve(to: CGPoint(x: 5.3, y: 9.1), control: CGPoint(x: 4.2, y: 9.1))
        p.closeSubpath()
        for (y, xs) in [(11.4, [7.6, 10.6, 13.6]), (14.0, [7.3, 10.4, 13.5])] {
            for x in xs { p.addEllipse(in: CGRect(x: x - 0.95, y: y - 0.95, width: 1.9, height: 1.9)) }
        }
        p.addRoundedRect(in: CGRect(x: 3, y: 17.4, width: 18, height: 4.1), cornerSize: CGSize(width: 1.2, height: 1.2))
        p.addRoundedRect(in: CGRect(x: 10, y: 18.8, width: 4, height: 1.2), cornerSize: CGSize(width: 0.6, height: 0.6))
        return p.applying(CGAffineTransform(translationX: r.minX, y: r.minY).scaledBy(x: r.width / 24, y: r.height / 24))
    }
}

/// Une ligne de liste : ce que c'est, de qui, et ce qui compte à droite.
struct LigneGenre<Droite: View>: View {
    let genre: Genre
    let nom: String
    let sous: String
    var ouvrir: (() -> Void)?
    @ViewBuilder let droite: Droite

    var body: some View {
        if let ouvrir {
            Button(action: ouvrir) { contenu }.buttonStyle(BoutonLigne())
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
        } else {
            contenu.accessibilityElement(children: .combine)
        }
    }

    private var contenu: some View {
        HStack(spacing: 13) {
            PastilleGenre(genre)
            DeuxBouts { NomEtSous(nom: nom, sous: sous) } droite: { droite }
            if ouvrir != nil { Chevron() }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 10)
        .frame(minHeight: 64)
        .contentShape(.rect)
    }
}

extension LigneGenre where Droite == EmptyView {
    init(genre: Genre, nom: String, sous: String, ouvrir: (() -> Void)?) {
        self.init(genre: genre, nom: nom, sous: sous, ouvrir: ouvrir, droite: { EmptyView() })
    }
}

/// Un montant, au bout d'une ligne.
struct Somme: View {
    let montant: Montant
    var couleur = Color.encre

    var body: some View { Text(montant.complet).texte(16, .semibold, couleur).monospacedDigit().contentTransition(.numericText()) }
}

/// Le trait entre deux lignes rangées sous un même titre : il commence sous les mots.
struct TraitDecale: View {
    var body: some View { Trait().padding(.leading, 70) }
}
