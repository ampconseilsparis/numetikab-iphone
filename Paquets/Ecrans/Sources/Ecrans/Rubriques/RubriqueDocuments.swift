import Noyau
import SwiftUI

/// Les papiers de la société : ceux qu'on demande tout le temps, puis les autres, par rayon.
struct RubriqueDocuments: View {
    let espace: Espace

    var body: some View {
        let d = espace.documents, prets = d.documents.filter(\.pret)
        Feuille {
            if !espace.voitTout {
                CarteVide(titre: Textes.Papiers.reserve, texte: Textes.Papiers.reserveSous)
            } else {
                if let g = espace.gestion {
                    if !g.signatures.isEmpty {
                        Lignes(g.signatures) { s in
                            LigneGenre(genre: s.signeLe == nil ? .echeance : .deja, nom: s.nom,
                                       sous: s.signeLe.map { Textes.Signature.signee(Textes.quand($0, aujourdhui: espace.aujourdhui)) } ?? Textes.Signature.aSigner) { espace.eclairer(.signature(s.id)) }
                        }
                    }
                    if !g.lots.isEmpty { QuiDemande(espace: espace, lots: g.lots) }
                }
                if d.documents.isEmpty { CarteVide(titre: Textes.Papiers.videTitre, texte: Textes.Papiers.vide(espace.collaborateur)) }
                if !prets.isEmpty {
                    TitreGroupe(Textes.Papiers.prets).padding(.top, 8).padding(.bottom, -5)
                    Lignes(prets) { LigneDocument(espace: espace, document: $0, pret: true) }
                }
                if !d.documents.isEmpty, !d.rayons.isEmpty {
                    TitreGroupe(Textes.Papiers.vos).padding(.top, 2).padding(.bottom, -5)
                    Lignes(d.rayons) { r in LigneGenre(genre: Genre(rayon: r.id), nom: r.nom, sous: r.sous) { espace.ouvrir(.rayon(r.id)) } }
                }
            }
        }
        .bas {
            Button { espace.photographier(.courrier) } label: {
                Label { Text(Textes.Papiers.courrier) } icon: { Image(systemName: Icone.photo.rawValue).foregroundStyle(Color.jaune) }
            }
            .buttonStyle(BoutonPrincipal())
        }
    }
}

/// Un document : on touche la ligne pour le lire, la flèche pour l'envoyer.
private struct LigneDocument: View {
    let espace: Espace
    let document: DocumentClient
    var pret = false

    var body: some View {
        HStack(spacing: 0) {
            Button { espace.eclairer(.document(document.id)) } label: {
                HStack(spacing: 12) {
                    if pret { PointVert() }
                    NomEtSous(nom: document.nom, sous: document.sous)
                    Spacer(minLength: 0)
                }
                .padding(.leading, pret ? 12 : 16)
                .padding(.vertical, 8)
                .frame(minHeight: 58)
            }
            .buttonStyle(BoutonLigne())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            Group {
                if document.fichier == true {
                    Button { Task { await espace.partager([(nom: document.nom, piece: PieceRangee.document(document.id))]) } } label: { fleche }.disabled(espace.occupe)
                } else if espace.exemple {
                    ShareLink(item: PapierAEnvoyer(Feuillet(document)), preview: SharePreview(document.nom)) { fleche }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Textes.Papiers.partager(document.nom))
        }
    }

    private var fleche: some View {
        Image(systemName: Icone.partager.rawValue).font(.system(size: 18, weight: .medium)).foregroundStyle(Color.lien)
            .frame(width: 56, height: 58)
            .contentShape(.rect)
    }
}

struct PageRayon: View {
    let espace: Espace
    let id: Rayon.ID

    var body: some View {
        let d = espace.documents
        if let r = d.rayons.first(where: { $0.id == id }) {
            let la = d.documents.filter { $0.rayon == id }
            Feuille {
                EnTetePage(titre: r.nom) { espace.revenir() }
                if la.isEmpty {
                    Text(Textes.Papiers.rayonVide).texte(15, .regular, .gris).padding(.leading, 4)
                } else {
                    Lignes(la) { LigneDocument(espace: espace, document: $0) }
                }
            }
            .basLibre()
        }
    }
}

private extension Genre {
    /// Un rayon ajouté plus tard par le cabinet garde un dessin.
    init(rayon: Rayon.ID) {
        self = switch rayon {
        case "comptes": .echeance
        case "contrats": .achat
        case "equipe": .equipe
        default: .societe
        }
    }
}
