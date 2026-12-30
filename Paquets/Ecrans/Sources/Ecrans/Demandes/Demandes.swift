import Foundation
import Noyau
import SwiftUI

/// « Qui vous demande un papier ? » : la banque, un client, le propriétaire, un salarié. Le bon paquet est déjà fait.
struct QuiDemande: View {
    let espace: Espace
    let lots: [Lot]
    @Environment(\.dynamicTypeSize) private var taille

    var body: some View {
        TitreGroupe(Textes.Demandes.qui).padding(.top, 4).padding(.bottom, -5)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 11, alignment: .top), count: taille.isAccessibilitySize ? 1 : 2), spacing: 11) {
            ForEach(lots) { l in
                Button { espace.ouvrir(.lot(l.id)) } label: {
                    Carte {
                        VStack(alignment: .leading, spacing: 9) {
                            PastilleGenre(Genre(l.qui), cote: 38)
                            NomEtSous(nom: Textes.Demandes.nom(l.qui), sous: Textes.Demandes.court(l.pretes, sur: l.pieces.count))
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
            }
        }
    }
}

extension Genre {
    init(_ q: Lot.Qui) {
        self = switch q {
        case .banque: .banque
        case .client: .vente
        case .proprietaire: .societe
        case .salarie: .equipe
        }
    }
}

struct PageLot: View {
    let espace: Espace
    let id: Lot.ID

    var body: some View {
        if let l = espace.lot(id) {
            let prets = l.pieces.compactMap { p in p.etat == .prete ? espace.documents.documents.first { $0.id == p.document } : nil }
            Feuille {
                EnTetePage(titre: Textes.Demandes.nom(l.qui), genre: Genre(l.qui)) { espace.revenir() }
                Text(l.sous).texte(15, .regular, .encreDouce).padding(.leading, 4)
                Lignes(l.pieces) { p in LignePiece(espace: espace, piece: p) }
            }
            .bas {
                if !prets.isEmpty {
                    ShareLink(items: prets.map { PapierAEnvoyer(Feuillet($0)) }) { SharePreview($0.feuillet.titre) } label: { Text(Textes.Demandes.envoyer(prets.count)) }
                        .buttonStyle(BoutonPrincipal())
                }
            }
        }
    }
}

private struct LignePiece: View {
    let espace: Espace
    let piece: PieceDuLot

    var body: some View {
        switch piece.etat {
        case .prete:
            Button { if let d = piece.document { espace.eclairer(.document(d)) } } label: { ligne { Pastille(icone: Icone.coche.rawValue, cote: 34, fond: .vertPale, encre: .vertFonce) } droite: { Chevron() } }
                .buttonStyle(BoutonLigne())
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
        case .cabinet:
            ligne { Pastille(icone: Icone.attente.rawValue, cote: 34, fond: .ambreClair, encre: .ambreFonce) } droite: { Text(Textes.Demandes.termine(espace.collaborateur)).texte(14, .medium, .ambreFonce) }
                .accessibilityElement(children: .combine)
        case .photo:
            ligne { Pastille(icone: Icone.photo.rawValue, cote: 34, fond: .bleuPale, encre: .marine) } droite: {
                Button(Textes.Demandes.photo) { espace.photographier(.courrier) }.buttonStyle(BoutonLien())
            }
        }
    }

    private func ligne(@ViewBuilder gauche: () -> some View, @ViewBuilder droite: () -> some View) -> some View {
        HStack(spacing: 13) {
            gauche()
            DeuxBouts { NomEtSous(nom: piece.nom, sous: piece.sous) } droite: { droite() }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 8)
        .frame(minHeight: 60)
        .contentShape(.rect)
    }
}

/// Un document à lire, puis à signer avec le doigt.
struct SceneSignature: View {
    @Bindable var espace: Espace
    let document: ASigner

    var body: some View {
        Scene {
            PapierEclaire(feuillet: feuillet, lumiere: .lu)
        } panneau: {
            if espace.signe, document.signeLe == nil { signer } else { lire }
        }
    }

    private var lire: some View {
        PanneauBas {
            TitreLu(nom: document.nom, sous: document.signeLe.map { Textes.Signature.signee(Textes.quand($0, aujourdhui: espace.aujourdhui)) } ?? document.texte).padding(.bottom, 12)
            ForEach(document.points, id: \.self) { LigneDetail(nom: $0.nom, valeur: $0.valeur) }
            if document.signeLe != nil { Text(Textes.Signature.gardee).texte(14, .regular, .encreDouce).padding(.top, 10) }
        } boutons: {
            if document.signeLe == nil {
                CoteACote {
                    Button(Textes.Envoi.uneQuestion) { espace.demander(sur: document.nom) }.buttonStyle(BoutonSecond())
                    Button(Textes.Signature.signer) { withAnimation(espace.mouvement(.glisse)) { espace.signe = true } }.buttonStyle(BoutonPrincipal())
                }
            } else {
                Button(Textes.Papiers.clair) { espace.eteindre() }.buttonStyle(BoutonPrincipal())
            }
        }
    }

    private var signer: some View {
        PanneauBas {
            TitrePanneau(Textes.Signature.titre).padding(.bottom, 12)
            CadreSignature(trace: $espace.trace)
            Text(Textes.Signature.accord).texte(14, .regular, .encreDouce).padding(.top, 10)
        } boutons: {
            CoteACote {
                Button(Textes.Signature.recommencer) { espace.trace = [] }.buttonStyle(BoutonSecond()).disabled(espace.trace.isEmpty)
                Button(Textes.Signature.signer) { espace.signer(document) }.buttonStyle(BoutonPrincipal()).disabled(!espace.signatureTracee)
            }
        }
    }

    private var feuillet: Feuillet {
        Feuillet(titre: document.nom, sous: document.de, pied: document.points.suffix(2).map { .init(nom: $0.nom, valeur: $0.valeur) })
    }
}

private struct CadreSignature: View {
    @Binding var trace: [[CGPoint]]
    @State private var pose = false

    var body: some View {
        Canvas { dessin, taille in
            var base = Path()
            base.move(to: CGPoint(x: 24, y: taille.height - 34))
            base.addLine(to: CGPoint(x: taille.width - 24, y: taille.height - 34))
            dessin.stroke(base, with: .color(.bordure), lineWidth: 1)
            for t in trace {
                var p = Path()
                p.addLines(t)
                dessin.stroke(p, with: .color(.encre), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(height: 168)
        .background(Color.fond, in: .rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.bordure, lineWidth: 1.5) }
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { g in
                    if pose, !trace.isEmpty { trace[trace.count - 1].append(g.location) } else { trace.append([g.location]) }
                    pose = true
                }
                .onEnded { _ in pose = false }
        )
        .accessibilityElement()
        .accessibilityLabel(Textes.Signature.cadre)
        .accessibilityDirectTouch(true)
    }
}
