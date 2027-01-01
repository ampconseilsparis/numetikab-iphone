import Noyau
import SwiftUI

/// L'année en quelques gestes : un par fournisseur, le plus gros d'abord.
struct PageAnnee: View {
    let espace: Espace

    var body: some View {
        if let b = espace.bilan {
            Feuille {
                HStack(spacing: 8) {
                    EnTetePage(titre: Textes.Bilan.titre(b.annee)) { espace.revenir() }
                    if let pret = Textes.Bilan.pret(b) { Text(pret).texte(15, .semibold, .vertFonce).monospacedDigit().contentTransition(.numericText()) }
                }
                if b.total > .zero { Route(bilan: b).padding(.top, -8) }
                let suite = Array(b.gestes.dropFirst(3)), courte = Self.courte(suite)
                groupe(Textes.Bilan.dabord, Array(b.gestes.prefix(3)))
                groupe(Textes.Bilan.ensuite, courte)
                if courte.count < suite.count {
                    Button(Textes.Pochettes.autres(suite.count - courte.count)) { espace.revenir() }.buttonStyle(BoutonLien()).frame(maxWidth: .infinity)
                }
                if let petits = b.petits, !b.fini { PetitsTicketsLigne(petits: petits) { espace.sePasserDesPetits() } }
                if let p = b.puis { Text(Textes.Bilan.puis(p)).texte(14, .regular, .gris).padding(.leading, 4) }
            }
            .bas {
                if let g = b.aFaire.first {
                    Button(b.aFaire.count == b.gestes.count ? Textes.Bilan.commencer(g) : Textes.Bilan.suivant(g)) { espace.ouvrir(espace.page(de: g)) }
                        .buttonStyle(BoutonPrincipal())
                } else {
                    Text(suite(b)).texte(15.5, .semibold, .vertFonce)
                        .multilineTextAlignment(.center)
                        .padding(14)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(Color.vertPale, in: .rect(cornerRadius: 19))
                }
            }
        }
    }

    /// Des dizaines de fournisseurs se rangent dans Achats. Ici, les plus gros, et toujours le stock et la caisse.
    private static func courte(_ suite: [Geste]) -> [Geste] {
        guard suite.count > 7 else { return suite }
        return suite.filter { $0.genre != .chiffres }.prefix(4) + suite.filter { $0.genre == .chiffres }
    }

    /// Plus aucun geste à faire : ce qui va se passer, et si ça dépend encore de lui.
    private func suite(_ b: BilanEnCours) -> String {
        if b.fini { return Textes.Bilan.complet(b, espace.aujourdhui) }
        if b.demandes.isEmpty { return Textes.Bilan.petitsSuite }
        return Textes.Bilan.fermerSuite(seul: espace.arriveSeul || !b.demandes.contains { $0.etat == .demande })
    }

    @ViewBuilder private func groupe(_ titre: String, _ gestes: [Geste]) -> some View {
        if !gestes.isEmpty {
            TitreGroupe(titre).padding(.bottom, -5)
            Lignes(gestes) { g in LigneGeste(geste: g, aujourdhui: espace.aujourdhui) { espace.ouvrir(espace.page(de: g)) } }
        }
    }
}

private struct LigneGeste: View {
    let geste: Geste
    let aujourdhui: Jour
    let ouvrir: () -> Void

    var body: some View {
        Button(action: ouvrir) {
            HStack(spacing: 12) {
                Pastille(icone: icone.rawValue, cote: 36, fond: fond, encre: encre)
                DeuxBouts {
                    NomEtSous(nom: geste.nom, sous: Textes.Bilan.etat(geste, aujourdhui: aujourdhui), couleur: geste.etat == nil ? .gris : encre)
                } droite: {
                    if montant > .zero { Text(montant.rond).texte(16, .semibold, geste.etat == nil ? .encre : .gris).monospacedDigit() }
                }
                Chevron().opacity(geste.etat == .recu ? 0 : 1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 57)
        }
        .buttonStyle(BoutonLigne())
        .disabled(geste.etat == .recu)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// Ce qui manque encore. Une fois tout reçu, ce que ça pesait.
    private var montant: Montant { geste.etat == .recu ? geste.montant : geste.montantManquant }

    private var icone: Icone {
        switch geste.etat {
        case .recu: .coche
        case .force: .attention
        case .demande: .attente
        case .attend: .nuage
        case .lecture: .fichier
        case nil: geste.genre == .mail ? .mail : geste.unParUn ? .camera : geste.genre == .fichier ? .fichier : .calcul
        }
    }

    private var fond: Color {
        switch geste.etat {
        case .recu: .vertPale
        case .force, .attend: .ambreClair
        case .demande, .lecture, nil: Color(0xE9EEFA)
        }
    }

    private var encre: Color {
        switch geste.etat {
        case .recu: .vertFonce
        case .force, .attend: .ambreFonce
        case .demande, .lecture, nil: .lien
        }
    }
}

private struct PetitsTicketsLigne: View {
    let petits: PetitsTickets
    let sEnPasser: () -> Void

    var body: some View {
        DeuxBouts {
            Text("\(Text(Textes.Bilan.petits(petits.nombre)).fontWeight(.semibold))\(Text(Textes.Bilan.petitsTotal(petits.montant)))").texte(14.5, .regular, .encreDouce)
        } droite: {
            Button(Textes.Bilan.mEnPasse, action: sEnPasser).buttonStyle(BoutonLien(couleur: .vertFonce))
        }
        .padding(.horizontal, 4)
    }
}
