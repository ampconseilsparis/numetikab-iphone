import Noyau
import SwiftUI

/// L'appareil photo, sur tout l'écran : ce qu'il voit, le cadre où poser un papier, et le papier qui vient d'être pris.
struct FondPhoto: View {
    let espace: Espace
    let m: Mesures

    private var prise: Prise { espace.prise }

    var body: some View {
        ZStack {
            table
            papier
            // Le bas s'assombrit sous les cartes et les pochettes, jamais sur le papier.
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: Color(0x120802).opacity(0.62), location: 0.45), .init(color: Color(0x120802).opacity(0.82), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: m.ecran.height - m.cadre.maxY)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .allowsHitTesting(false)
            if attendUnPapier { cadreVide.transition(.opacity) }
        }
        .contentShape(.rect)
        // Vers le haut, n'importe où sur la photo : les cartes.
        .gesture(DragGesture(minimumDistance: 30).onEnded { g in
            if g.translation.height < -60, !espace.jeu.isEmpty { espace.aller(.cartes) }
        })
    }

    /// L'appareil est éteint : une table sombre, le temps qu'il s'allume.
    private var table: some View {
        Color.table.overlay {
            RadialGradient(colors: [Color(0x6B4527), Color(0x3E2614), .table], center: UnitPoint(x: 0.5, y: 0.4), startRadius: 0, endRadius: max(300, m.ecran.height * 0.62))
        }
        .overlay(alignment: .top) {
            LinearGradient(colors: [Color(0x120802).opacity(0.55), .clear], startPoint: .top, endPoint: .bottom).frame(height: 200)
        }
        .accessibilityHidden(true)
    }

    /// Une question se pose : le papier remonte au-dessus du panneau. Sinon, ce que voit l'appareil, et celui qui se lit encore.
    @ViewBuilder private var papier: some View {
        if prise.etape.demande {
            if let c = espace.enMain { ImagePapier(cliche: c, place: m.remonte.size, zones: 3).position(x: m.remonte.midX, y: m.remonte.midY) }
        } else {
            if prise.etape != .coupe {
                espace.appareil.image(espace.sujet, lumiere, cadre: m.cadre).accessibilityLabel(Textes.Voix.viseur)
            }
            if let c = seLit { ImagePapier(cliche: c, place: m.cadre.size).position(x: m.cadre.midX, y: m.cadre.midY).transition(.identity).accessibilityHidden(true) }
        }
    }

    private var lumiere: Lumiere {
        switch prise.etape {
        case .vise, .coupe: .vise
        case .net: .net
        case .prend: .eclair
        case .refus: .refus
        case .lit, .carte, .doute, .autreMois, .partiel: .lu
        }
    }

    /// Pris, pas encore rangé : il reste sous les yeux. Dès qu'un autre papier s'immobilise, il lui laisse la place.
    private var seLit: Cliche? {
        guard espace.vue == .photo, espace.envol == nil, !prise.compte, prise.etape != .prend else { return nil }
        if let premiere = prise.tenues.first { return premiere.apercu }
        return espace.enLecture ? prise.pile.last?.apercu : nil
    }

    // MARK: Le cadre vide

    private var attendUnPapier: Bool {
        espace.vue == .photo && prise.etape == .vise && espace.envol == nil && seLit == nil && espace.etat != .ouvre
    }

    private var cadreVide: some View {
        Text(espace.appareil.seul ? Textes.Accueil.posezIci : Textes.Accueil.posezEtTouchez)
            .texte(19, .semibold, .white)
            .dynamicTypeSize(...(.accessibility1))
            .multilineTextAlignment(.center)
            .lineSpacing(3)
            .minimumScaleFactor(0.7)
            .shadow(color: Color(0x140800).opacity(0.8), radius: 5, y: 1)
            .padding(14)
            .frame(width: m.vide.width, height: m.vide.height)
            .background(Color(0x140800).opacity(0.16), in: .rect(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.72), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [9, 8])) }
            .position(x: m.vide.midX, y: m.vide.midY)
            .allowsHitTesting(false)
    }
}
