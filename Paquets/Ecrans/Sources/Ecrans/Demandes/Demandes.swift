import Foundation
import Noyau
import SwiftUI

/// « Un dossier complet » : pour la banque, un client, le propriétaire, un salarié. Le bon paquet est déjà fait.
struct QuiDemande: View {
    let espace: Espace
    let lots: [Lot]
    @Environment(\.dynamicTypeSize) private var taille

    var body: some View {
        TitrePoche(texte: Textes.Accueil.dossiers, encre: Pochette.documents.encre).padding(.top, 8)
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
            let vrais = prets.filter { $0.fichier == true }
            Feuille {
                EnTetePage(titre: Textes.Demandes.nom(l.qui), genre: Genre(l.qui)) { espace.revenir() }
                Text(l.sous).texte(15, .regular, .encreDouce).padding(.leading, 4)
                Lignes(l.pieces) { p in LignePiece(espace: espace, piece: p) }
            }
            .bas {
                if !vrais.isEmpty {
                    Button(Textes.Demandes.envoyer(vrais.count)) { Task { await espace.partager(vrais.map { (nom: $0.nom, piece: PieceRangee.document($0.id)) }) } }
                        .buttonStyle(BoutonPrincipal())
                        .disabled(espace.occupe)
                } else if espace.exemple, !prets.isEmpty {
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
            Button { if let d = piece.document, espace.documents.documents.contains(where: { $0.id == d }) { espace.eclairer(.document(d)) } } label: { ligne(fleche: true) { Pastille(icone: Icone.coche.rawValue, cote: 34, fond: .vertPale, encre: .vertFonce) } droite: { EmptyView() } }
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
        case .aDemander:
            let demandee = espace.estDemandee(piece)
            ligne { Pastille(icone: (demandee ? Icone.attente : .question).rawValue, cote: 34, fond: .ambreClair, encre: .ambreFonce) } droite: {
                if demandee {
                    Text(Textes.Demandes.demande).texte(14, .medium, .ambreFonce)
                } else {
                    Button(Textes.Demandes.demander) { espace.demander(piece: piece) }.buttonStyle(BoutonLien()).accessibilityLabel(Textes.Demandes.demander + ", " + piece.nom)
                }
            }
        }
    }

    private func ligne(fleche: Bool = false, @ViewBuilder gauche: () -> some View, @ViewBuilder droite: () -> some View) -> some View {
        HStack(spacing: 13) {
            gauche()
            DeuxBouts { NomEtSous(nom: piece.nom, sous: piece.sous) } droite: { droite() }
            if fleche { Chevron() }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 8)
        .frame(minHeight: 60)
        .contentShape(.rect)
    }
}

/// Le cadre où signer avec le doigt.
struct CadreSignature: View {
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
