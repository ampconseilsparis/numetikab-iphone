import Noyau
import SwiftUI

/// Tout ce qui est arrivé : ce que c'est, de qui, et où il en est. Et ce qu'il a dit ne pas avoir, pour qu'il puisse changer.
struct PageDejaLa: View {
    @Bindable var espace: Espace
    /// Un seul genre de papier, ou tous.
    @State private var genre: Genre?

    var body: some View {
        Feuille {
            EnTetePage(titre: Textes.Factures.dejaLa) { espace.revenir() }
            if let mois = espace.mois, mois.sansVous > 0 {
                Carte {
                    LigneReglage(icone: .sansVous, nom: Textes.Factures.sansVous, valeur: Textes.papiers(mois.sansVous)) { espace.ouvrir(.sansVous) }
                }
            }
            if let dits = espace.mois?.sansPapier, !dits.isEmpty {
                TitreGroupe(Textes.Factures.pasLes(dits.count))
                Lignes(dits) { d in LigneSansPapier(dit: d, collaborateur: espace.collaborateur) { espace.ouvrir(.fournisseur(d.fournisseur.id)) } }
            }
            if espace.papiers.isEmpty {
                CarteVide(titre: Textes.Factures.videRecu, texte: Textes.Factures.videRecuSous)
            } else {
                ChampRecherche(invite: Textes.Factures.chercher, texte: $espace.recherche)
                let genres = Genre.allCases.filter { g in espace.papiers.contains { Genre($0) == g } }
                if genres.count > 1 { Filtres(genres: genres, choisi: $genre) }
                let groupes = Groupe.ranger(espace.trouves.filter { genre == nil || Genre($0) == genre }, aujourdhui: espace.aujourdhui)
                if groupes.isEmpty { Text(Textes.Factures.rienTrouve).texte(15, .regular, .gris).padding(.leading, 4) }
                ForEach(groupes) { g in
                    TitreGroupe(g.nom)
                    Lignes(g.papiers) { p in LignePapier(papier: p) { espace.eclairer(.papier(p.id)) } }
                }
            }
        }
        .bas { BasPhoto(espace: espace) }
    }
}

/// Chez qui, ce qu'il en a dit, et combien. Au doigt, la fiche s'ouvre avec « Changer ».
private struct LigneSansPapier: View {
    let dit: PaiementExplique
    let collaborateur: String
    let ouvrir: () -> Void

    var body: some View {
        let f = dit.fournisseur
        LigneGenre(genre: Genre(f.nature), nom: f.nature.duMois ? Textes.Factures.genre(f) : f.nom,
                   sous: Textes.SansPapier.etat(dit.motif, f.nature, collaborateur: collaborateur), ouvrir: ouvrir, droite: {
            if let m = dit.paiement.montant { Somme(montant: m) }
        })
    }
}

/// « Tout », « Banque », « Achats » : un doigt suffit pour n'en voir qu'un genre.
private struct Filtres: View {
    let genres: [Genre]
    @Binding var choisi: Genre?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                filtre(nil, Textes.Factures.tout)
                ForEach(genres, id: \.self) { g in filtre(g, Self.nom(g)) }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -16)
        .sensoryFeedback(.selection, trigger: choisi)
    }

    private func filtre(_ g: Genre?, _ nom: String) -> some View {
        let la = g == choisi
        return Button {
            withAnimation(.bref) { choisi = g }
        } label: {
            Text(nom).texte(14.5, .semibold, la ? .white : .encreDouce)
                .padding(.horizontal, 15)
                .frame(minHeight: 40)
                .background(la ? Color.marine : .white, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(la ? .isSelected : [])
    }

    private static func nom(_ g: Genre) -> String {
        switch g {
        case .banque: Textes.Factures.genreBanque
        case .caisse: Textes.Factures.genreCaisse
        case .achat: Textes.Factures.genreAchats
        case .vente: Textes.Factures.genreVentes
        case .document: Textes.Factures.genreDocuments
        case .echeance, .equipe, .deja, .societe, .courrier: Textes.Factures.genreAutres
        }
    }
}

/// Les papiers d'un même jour, ou d'un même mois.
struct Groupe: Identifiable {
    let nom: String
    var papiers: [Papier]
    var id: String { nom }

    static func ranger(_ papiers: [Papier], aujourdhui: Jour) -> [Groupe] {
        var groupes: [Groupe] = []
        for p in papiers {
            let nom = Textes.Factures.groupe(p.arrivee, aujourdhui: aujourdhui)
            if let i = groupes.firstIndex(where: { $0.nom == nom }) { groupes[i].papiers.append(p) } else { groupes.append(Groupe(nom: nom, papiers: [p])) }
        }
        return groupes
    }
}

struct LignePapier: View {
    let papier: Papier
    let ouvrir: () -> Void
    @Environment(\.dynamicTypeSize) private var taille

    var body: some View {
        let fini = papier.etape == .rapprochee && papier.etat == nil
        Button(action: ouvrir) {
            HStack(spacing: 13) {
                PastilleGenre(Genre(papier))
                DeuxBouts {
                    NomEtSous(nom: papier.fournisseur, sous: Textes.Factures.sousPapier(papier))
                } droite: {
                    VStack(alignment: taille.isAccessibilitySize ? .leading : .trailing, spacing: 1) {
                        if let m = papier.montant { Text(m.complet).texte(16, .semibold, .encre).monospacedDigit() }
                        Text(Textes.Envoi.ou(papier)).texte(13.5, .medium, fini ? .vertFonce : .gris)
                            .contentTransition(.opacity)
                    }
                }
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 8)
            .frame(minHeight: 64)
        }
        .buttonStyle(BoutonLigne())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

struct ChampRecherche: View {
    let invite: String
    @Binding var texte: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: Icone.chercher.rawValue).font(.system(size: 16, weight: .medium)).foregroundStyle(Color.gris).accessibilityHidden(true)
            TextField(invite, text: $texte, prompt: Text(invite).foregroundStyle(Color.gris))
                .texte(16, .regular, .encre)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityLabel(invite)
            if !texte.isEmpty {
                Button { texte = "" } label: {
                    Image(systemName: Icone.effacer.rawValue).foregroundStyle(Color.chevron).frame(width: 36, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Textes.effacer)
            }
        }
        .padding(.leading, 15)
        .padding(.trailing, texte.isEmpty ? 15 : 4)
        .frame(minHeight: 48)
        .background(.white, in: .rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).stroke(Color.marine.opacity(0.06), lineWidth: 1) }
    }
}
