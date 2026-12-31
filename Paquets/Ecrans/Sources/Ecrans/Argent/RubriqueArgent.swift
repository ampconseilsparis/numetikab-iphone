import Foundation
import Noyau
import SwiftUI

/// L'argent de la société : ce qui est vraiment à elle, ce qui rentre, ce qui part.
struct RubriqueArgent: View {
    let espace: Espace

    var body: some View {
        Feuille {
            if let a = espace.argent {
                CarteCompte(espace: espace, argent: a)
                if let d = a.doublon { CarteDoublon(espace: espace, doublon: d) }
                if !a.aEncaisser.isEmpty {
                    Carte {
                        TitreCarte(Textes.Argent.aEncaisser, a.aEncaisser.map(\.montant).reduce(.zero, +), couleur: Color(0x178A5B))
                        ForEach(a.aEncaisser) { c in
                            Trait()
                            LigneCreance(creance: c, aujourdhui: espace.aujourdhui) { Task { await espace.relancer(c) } }
                        }
                    }
                }
                if let demandees = a.factures, !demandees.isEmpty { CarteDemandees(factures: demandees, collaborateur: espace.collaborateur) }
                if a.aPayer.isEmpty {
                    CarteVide(titre: Textes.Argent.aPayer, texte: a.sansTva == true ? Textes.Argent.sansTVA : Textes.Argent.rienAPayer)
                } else {
                    CarteAPayer(argent: a, aujourdhui: espace.aujourdhui)
                }
                Carte {
                    if let b = a.bilanDuMois {
                        LigneGenre(genre: .societe, nom: Textes.Argent.leMois(b.mois), sous: Textes.Argent.surCent) { espace.ouvrir(.votreMois) }
                        Trait()
                    }
                    LigneGenre(genre: .achat, nom: Textes.Argent.titreAvances, sous: a.du > .zero ? Textes.Argent.vousDoit(a.du) : Textes.Argent.rienDu) { espace.ouvrir(.avances) }
                }
            } else if espace.etat == .pret {
                CarteVide(titre: Paroles.argentVide.texte, texte: "")
            }
        }
        .bas {
            if espace.argent != nil {
                CoteACote {
                    Button(Textes.Argent.faireFacture) { espace.ouvrir(.facture) }.buttonStyle(BoutonPrincipal())
                    Button(Textes.Argent.avance) { espace.ouvrir(.avances) }.buttonStyle(BoutonSecond())
                }
            }
        }
    }
}

/// Le titre d'une carte, et son total au bout.
struct TitreCarte: View {
    let nom: String
    let total: Montant
    let couleur: Color
    init(_ nom: String, _ total: Montant, couleur: Color = .encre) {
        self.nom = nom
        self.total = total
        self.couleur = couleur
    }

    var body: some View {
        DeuxBouts {
            Text(nom).font(.titre(17)).foregroundStyle(Color.encre)
        } droite: {
            Text(total.rond).font(.titre(17)).foregroundStyle(couleur).monospacedDigit()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 50)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct CarteCompte: View {
    let espace: Espace
    let argent: Argent
    @Environment(\.dynamicTypeSize) private var taille

    var body: some View {
        Carte {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 13) {
                    PastilleGenre(.banque)
                    DeuxBouts {
                        NomEtSous(nom: argent.banque, sous: Textes.Argent.promis(argent.promis(espace.aujourdhui)))
                    } droite: {
                        VStack(alignment: taille.isAccessibilitySize ? .leading : .trailing, spacing: 1) {
                            Text(argent.solde.rond).font(.titre(20)).foregroundStyle(Color.encre).monospacedDigit()
                            if let le = argent.calculeLe { Text(Textes.Argent.calcule(le, aujourdhui: espace.aujourdhui)).texte(13.5, .regular, .gris) }
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                Courbe(prevision: Prevision(argent, aujourdhui: espace.aujourdhui))
                CoteACote {
                    ForEach(Idee.Genre.allCases, id: \.self) { g in
                        Button(Textes.Argent.idee(g)) { espace.envisager(g) }.buttonStyle(BoutonCarte(serre: true))
                    }
                }
            }
            .padding(15)
        }
    }
}

private struct CarteDoublon: View {
    let espace: Espace
    let doublon: Doublon

    var body: some View {
        Carte {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 13) {
                    Pastille(icone: Icone.attention.rawValue, cote: 42, fond: .ambreClair, encre: .ambreFonce)
                    NomEtSous(nom: Textes.Argent.doublon(doublon), sous: doublon.suite.map(Textes.Argent.suite) ?? Textes.Argent.doublonSous(doublon))
                }
                .accessibilityElement(children: .combine)
                if doublon.suite == nil {
                    CoteACote {
                        Button(Textes.Argent.normal) { Task { await espace.repondre(doublon: doublon, .normal) } }.buttonStyle(BoutonCarte())
                        Button(Textes.Argent.reclamer) { Task { await espace.repondre(doublon: doublon, .reclame) } }.buttonStyle(BoutonCarte(plein: true))
                    }
                }
            }
            .padding(15)
        }
    }
}

private struct LigneCreance: View {
    let creance: Creance
    let aujourdhui: Jour
    let relancer: () -> Void
    @State private var ouverte = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LigneGenre(genre: .vente, nom: creance.client, sous: creance.objet + ", " + Textes.Argent.avant(creance.avant, aujourdhui: aujourdhui), ouvrir: nil, droite: { Somme(montant: creance.montant) })
            if let factures = creance.factures, factures.count > 1 { detail(factures) }
            Group {
                if creance.relance == true {
                    Label(Textes.Argent.relance, systemImage: Icone.coche.rawValue).texte(14.5, .semibold, .vertFonce).frame(minHeight: 40)
                } else {
                    Button(Textes.Argent.relancer, action: relancer).buttonStyle(BoutonLien())
                }
            }
            .padding(.leading, 70)
            .padding(.top, -8)
            .padding(.bottom, 4)
        }
    }

    /// Un client qui doit plusieurs factures n'a qu'une ligne : elles se lisent dessous.
    private func detail(_ factures: [FactureDue]) -> some View {
        let reste = creance.montant.centimes - factures.map(\.montant.centimes).reduce(0, +)
        return VStack(alignment: .leading, spacing: 0) {
            if ouverte {
                ForEach(Array(factures.enumerated()), id: \.offset) { _, f in LigneDetail(nom: f.objet, valeur: f.montant.rond) }
                if reste > 0 { LigneDetail(nom: Textes.Argent.lesAutres, valeur: Montant(centimes: reste).rond) }
            }
            Button(ouverte ? Textes.Argent.cacherFactures : Textes.Argent.voirFactures) { withAnimation(.bref) { ouverte.toggle() } }.buttonStyle(BoutonLien())
        }
        .padding(.leading, 70)
        .padding(.trailing, 15)
        .padding(.top, -8)
    }
}

/// Ce qu'il a demandé : le cabinet les fait, puis le dit.
private struct CarteDemandees: View {
    let factures: [FactureDemandee]
    let collaborateur: String

    var body: some View {
        Carte {
            Text(Textes.Argent.demandees).font(.titre(17)).foregroundStyle(Color.encre).padding(.horizontal, 16).frame(minHeight: 50).accessibilityAddTraits(.isHeader)
            ForEach(factures) { f in
                Trait()
                LigneGenre(genre: .vente, nom: f.client, sous: Textes.Argent.etat(f, collaborateur), ouvrir: nil, droite: { Somme(montant: f.montant) })
            }
        }
    }
}

/// Un jour, comme sur une page de calendrier.
struct PastilleJour: View {
    let jour: Jour

    var body: some View {
        VStack(spacing: -1) {
            Text(String(jour.jour)).font(.custom("Montserrat-SemiBold", fixedSize: 17)).foregroundStyle(Color.encre)
            Text(Jour.moisCourts[jour.mois - 1]).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.gris)
        }
        .frame(width: 42, height: 42)
        .background(Color.bleuPale, in: .rect(cornerRadius: 12.6))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(jour.long)
    }
}

private struct CarteAPayer: View {
    let argent: Argent
    let aujourdhui: Jour
    @State private var ouverte: Echeance.ID?

    var body: some View {
        Carte {
            TitreCarte(Textes.Argent.aPayer, argent.promis(aujourdhui))
            ForEach(argent.aPayer) { e in
                Trait()
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 13) {
                        PastilleJour(jour: e.jour)
                        DeuxBouts { NomEtSous(nom: e.nom, sous: e.sous) } droite: { Text(e.montant.rond).texte(16, .semibold, .encre).monospacedDigit() }
                    }
                    .padding(.horizontal, 15)
                    .padding(.vertical, 10)
                    .frame(minHeight: 62)
                    .accessibilityElement(children: .combine)
                    if let lignes = e.calcul { calcul(e, lignes) }
                }
            }
            if argent.sansTva == true {
                Trait()
                Text(Textes.Argent.sansTVA).texte(14.5, .regular, .encreDouce).padding(.horizontal, 16).padding(.vertical, 12)
            }
        }
    }

    @ViewBuilder private func calcul(_ e: Echeance, _ lignes: [LigneCalcul]) -> some View {
        let la = ouverte == e.id
        VStack(alignment: .leading, spacing: 0) {
            if la {
                ForEach(lignes, id: \.self) { LigneDetail(nom: $0.nom, valeur: $0.montant.rond) }
            }
            Button(la ? Textes.Argent.cacherCalcul : Textes.Argent.voirCalcul) { withAnimation(.bref) { ouverte = la ? nil : e.id } }.buttonStyle(BoutonLien())
        }
        .padding(.leading, 70)
        .padding(.trailing, 15)
        .padding(.top, -6)
        .padding(.bottom, 4)
    }
}

// MARK: La courbe

/// Le compte dans les trois mois qui viennent. On pose le doigt dessus pour lire un jour.
struct Courbe: View {
    let prevision: Prevision
    /// Avant l'idée : en gris, pour voir la différence.
    var avant: Prevision?
    @State private var doigt: Int?

    private struct Mois {
        let rang: Int
        let nom: String
    }

    private var bleu: Color { Genre.banque.couleur }

    var body: some View {
        let bas = prevision.auPlusBas, rang = doigt ?? bas.rang
        VStack(alignment: .leading, spacing: 6) {
            Text(doigt == nil ? Textes.Argent.bas(bas.solde, prevision.jour(bas.rang), ventes: prevision.avecVentes) : Textes.Argent.leJour(prevision.jour(rang), prevision.solde(rang)))
                .texte(14, .medium, bas.solde.centimes < 0 && doigt == nil ? Color(0xB3261E) : .encreDouce).monospacedDigit()
            GeometryReader { g in
                let taille = CGSize(width: g.size.width, height: g.size.height - 20)
                ZStack(alignment: .topLeading) {
                    aire(taille).fill(LinearGradient(colors: [bleu.opacity(0.22), bleu.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    if echelle.lowerBound < 0 {
                        Path { p in
                            p.move(to: CGPoint(x: 0, y: y(0, taille)))
                            p.addLine(to: CGPoint(x: taille.width, y: y(0, taille)))
                        }
                        .stroke(Color(0xB3261E).opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    }
                    if let avant { ligne(avant.soldes, taille).stroke(Color.chevron, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [5, 5])) }
                    ligne(prevision.soldes, taille).stroke(bleu, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    if doigt != nil {
                        Rectangle().fill(Color.chevron).frame(width: 1, height: taille.height).offset(x: x(rang, taille))
                    }
                    Circle().fill(prevision.soldes[rang] < 0 ? Color(0xC23B3B) : bleu).stroke(.white, lineWidth: 2).frame(width: 11, height: 11)
                        .offset(x: x(rang, taille) - 5.5, y: y(prevision.soldes[rang], taille) - 5.5)
                    ForEach(mois, id: \.rang) { m in
                        Text(m.nom).font(.system(size: 12)).foregroundStyle(Color.gris).offset(x: x(m.rang, taille), y: taille.height + 5)
                    }
                }
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { doigt = max(0, min(Prevision.jours, Int(($0.location.x / max(1, taille.width) * CGFloat(Prevision.jours)).rounded()))) }
                        .onEnded { _ in withAnimation(.bref) { doigt = nil } }
                )
            }
            .frame(height: 126)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Textes.Argent.ditLaCourbe(prevision.solde(0), bas.solde, prevision.jour(bas.rang), ventes: prevision.avecVentes))
    }

    /// Le premier jour, puis chaque début de mois. Un nom trop près du bord ne s'écrit pas.
    private var mois: [Mois] {
        (0...Prevision.jours).compactMap { r in
            let j = prevision.jour(r)
            guard r == 0 || j.jour == 1, r < Prevision.jours - 10 else { return nil }
            return Mois(rang: r, nom: Jour.nom(duMois: j.mois))
        }
    }

    private var echelle: ClosedRange<Double> {
        let tous = prevision.soldes + (avant?.soldes ?? [])
        return min(0, tous.min() ?? 0) * 1.12...max(1000, tous.max() ?? 0) * 1.06
    }
    private func x(_ rang: Int, _ t: CGSize) -> CGFloat { CGFloat(rang) / CGFloat(Prevision.jours) * t.width }
    private func y(_ v: Double, _ t: CGSize) -> CGFloat { t.height * (1 - CGFloat((v - echelle.lowerBound) / (echelle.upperBound - echelle.lowerBound))) }

    private func ligne(_ v: [Double], _ t: CGSize) -> Path {
        Path { p in p.addLines(v.enumerated().map { CGPoint(x: x($0.offset, t), y: y($0.element, t)) }) }
    }
    private func aire(_ t: CGSize) -> Path {
        var p = ligne(prevision.soldes, t)
        p.addLine(to: CGPoint(x: t.width, y: y(0, t)))
        p.addLine(to: CGPoint(x: 0, y: y(0, t)))
        p.closeSubpath()
        return p
    }
}
