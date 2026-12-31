import Noyau
import SwiftUI

/// Tout ce qui manque chez un fournisseur : de quoi le demander d'un coup, puis chaque facture avec sa case.
struct PageFournisseur: View {
    let espace: Espace
    /// Son nom, sans accent ni forme juridique.
    let clef: String

    var body: some View {
        ScrollViewReader { lecteur in
            if let c = espace.chez(clef) {
                let force = c.geste.map { espace.force == $0.id } ?? false
                Feuille(remonte: force) {
                    EnTetePage(titre: Typo.afficher(c.nom)) { espace.revenir() }
                    // Avant les mois : sur un petit iPhone, sa dernière ligne passait sous les boutons.
                    if force, let g = c.geste {
                        Avertissement(alertes: PasserOutre.sansFacture(g.montantManquant, piece: g.piece, collaborateur: espace.collaborateur))
                            .transition(.offset(y: 12).combined(with: .opacity))
                    }
                    if c.manquent + c.demandees > 0 { carte(c) }
                    if let g = c.geste { SuiteDuGeste(espace: espace, geste: g, court: true) }
                    ForEach(espace.montres(c)) { m in
                        TitreGroupe(m.jour.map { Textes.Pochettes.mois($0, aujourdhui: espace.aujourdhui) } ?? Textes.Pochettes.jour(nil, aujourdhui: espace.aujourdhui)).padding(.bottom, -5)
                        Carte {
                            ForEach(m.achats) { a in
                                if a.id != m.achats.first?.id { Trait() }
                                LigneAchat(espace: espace, achat: a, titre: .jour).padding(.leading, 16).padding(.trailing, 8).id(a.id)
                            }
                        }
                    }
                }
                .bas { BoutonsFournisseur(espace: espace, chez: c, force: force) }
                .task { montrer(lecteur, .center) }
                // Touchée tout en bas, une ligne remonte jusqu'à montrer ses boutons.
                .onChange(of: espace.ligne) { montrer(lecteur) }
            }
        }
    }

    private func carte(_ c: Espace.Chez) -> some View {
        let nature = c.achats.first { $0.manque }?.nature ?? .facture
        return CarteMois(titre: Textes.Accueil.factures(c.manquent + c.demandees, nature, nil), montant: c.montant > .zero ? c.montant.rond : "", colonnes: espace.colonnes(c))
    }

    /// Sans endroit précis, la page ne bouge que si la ligne ne se voit pas en entier.
    private func montrer(_ lecteur: ScrollViewProxy, _ ou: UnitPoint? = nil) {
        guard let ligne = espace.ligne, espace.fournisseur(de: ligne)?.0.clef == clef else { return }
        guard !espace.fige else { return lecteur.scrollTo(ligne, anchor: ou) }
        Task {
            // La ligne n'est pas encore à sa taille quand elle vient de s'ouvrir.
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(espace.mouvement(.glisse)) { lecteur.scrollTo(ligne, anchor: ou) }
        }
    }
}

/// Tout d'un coup : le mail, le fichier, ou les photos l'une après l'autre.
private struct BoutonsFournisseur: View {
    let espace: Espace
    let chez: Espace.Chez
    let force: Bool

    var body: some View {
        if let g = chez.geste, g.aMontrer > 0 || chez.manquent == 0 {
            BoutonsGeste(espace: espace, geste: g, force: force, chez: chez.id)
        } else if chez.manquent > 0 {
            // Le fournisseur a déjà le mail, ou il n'y a que des factures de ce mois : elles se montrent une par une.
            VStack(spacing: 2) {
                CoteACote {
                    Button(Textes.Accueil.fichier) { espace.choisir(.fichiers, pour: .papier(nil), chez: chez.id) }.buttonStyle(BoutonSecond())
                    Button(chez.manquent > 1 ? Textes.Factures.photos(chez.manquent) : Textes.Factures.photo) { espace.photographier(.papier(nil), chez: chez.id) }
                        .buttonStyle(BoutonPrincipal())
                }
                if let g = chez.geste, g.etat == .demande { lien(Textes.Bilan.pasEnvoye, g) }
                if let g = chez.geste, g.etat == .force { lien(Textes.Bilan.changerDAvis, g) }
            }
        }
    }

    private func lien(_ nom: String, _ g: Geste) -> some View {
        Button(nom) { espace.seRaviser(g) }.buttonStyle(BoutonLien())
    }
}
