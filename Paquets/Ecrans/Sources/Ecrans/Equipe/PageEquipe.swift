import Foundation
import Noyau
import SwiftUI

/// L'équipe, vue par la personne qui dirige : les heures du mois, les absences qu'elle note, les bulletins, une embauche.
struct PageEquipe: View {
    let espace: Espace

    var body: some View {
        Feuille {
            EnTetePage(titre: Textes.Accueil.equipe) { espace.revenir() }
            if let e = espace.equipe {
                Carte {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Textes.Equipe.heuresDuMois(e.mois)).font(.titre(17)).foregroundStyle(Color.encre).accessibilityAddTraits(.isHeader)
                        if let quand = e.envoyees {
                            Text(Textes.Equipe.envoyees(Textes.quand(quand, aujourdhui: espace.aujourdhui))).texte(14, .medium, .vertFonce)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .frame(minHeight: 50)
                    ForEach(e.salaries) { s in
                        Trait()
                        LigneSalarie(salarie: s) { espace.ouvrir(.salarie(s.id)) }
                    }
                }
                if !e.embauches.isEmpty {
                    TitreGroupe(Textes.Equipe.arrivees).padding(.top, 2).padding(.bottom, -5)
                    Lignes(e.embauches) { n in LigneGenre(genre: .equipe, nom: n.nom, sous: Textes.Equipe.arrive(n), ouvrir: nil) }
                }
                Carte {
                    LigneGenre(genre: .deja, nom: Textes.Equipe.bulletins(e.bulletins), sous: Textes.Equipe.prets(e.salaries.count)) { espace.ouvrir(.bulletins) }
                }
            } else if espace.etat == .pret {
                CarteVide(titre: Paroles.equipeVide.texte, texte: "")
            }
        }
        .bas {
            if let e = espace.equipe {
                if e.envoyees == nil {
                    CoteACote {
                        Button(Textes.Equipe.envoyer) { espace.envoyerHeures() }.buttonStyle(BoutonPrincipal())
                        Button(Textes.Equipe.embaucher) { espace.ouvrir(.embauche) }.buttonStyle(BoutonSecond())
                    }
                } else {
                    Button(Textes.Equipe.embaucher) { espace.ouvrir(.embauche) }.buttonStyle(BoutonSecond(large: true))
                }
            }
        }
    }
}

/// Les initiales d'une personne, toujours de la même couleur.
struct Initiales: View {
    let salarie: Salarie
    var cote: CGFloat = 42
    private static let couleurs = [0x2F6BEB, 0xC2419A, 0x178A5B, 0xB87300, 0x6B5CE7, 0x0E877C]

    var body: some View {
        // La somme des lettres, et pas `hashValue` : elle ne change pas d'une ouverture à l'autre.
        let rang = salarie.entier.unicodeScalars.reduce(0) { $0 + Int($1.value) } % Self.couleurs.count
        Text(salarie.initiales).font(.system(size: cote * 0.36, weight: .semibold)).foregroundStyle(.white)
            .frame(width: cote, height: cote)
            .background(Color(UInt32(Self.couleurs[rang])), in: .circle)
            .accessibilityHidden(true)
    }
}

private struct LigneSalarie: View {
    let salarie: Salarie
    let ouvrir: () -> Void

    var body: some View {
        Button(action: ouvrir) {
            HStack(spacing: 13) {
                Initiales(salarie: salarie)
                DeuxBouts {
                    NomEtSous(nom: salarie.entier, sous: ceQuiChange, couleur: salarie.absences.isEmpty && salarie.ecart == nil ? .gris : .ambreFonce)
                } droite: {
                    Text(Textes.Equipe.heures(salarie.heures)).texte(15.5, .semibold, .encre).monospacedDigit()
                }
                Chevron()
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 9)
            .frame(minHeight: 62)
        }
        .buttonStyle(BoutonLigne())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var ceQuiChange: String {
        let mots = salarie.absences.map { Textes.Equipe.absence($0) } + (salarie.ecart.map { [Textes.Equipe.ecart($0)] } ?? [])
        return mots.isEmpty ? Textes.Equipe.habitude : mots.joined(separator: ", ")
    }
}

/// Une personne : ses heures en plus, ses absences.
struct PageSalarie: View {
    let espace: Espace
    let id: Salarie.ID
    @State private var genre = Absence.Genre.conge
    @State private var du: Jour?
    @State private var au: Jour?

    var body: some View {
        if let s = espace.salarie(id) {
            Feuille {
                EnTetePage(titre: s.entier) { espace.revenir() }
                Carte {
                    VStack(alignment: .leading, spacing: 10) {
                        DeuxBouts { Text(s.poste).texte(15.5, .regular, .encreDouce) } droite: { Text(Textes.Equipe.heures(s.heures)).texte(16, .semibold, .encre).monospacedDigit() }
                            .accessibilityElement(children: .combine)
                        Trait()
                        Text(Textes.Equipe.heuresEnPlus).texte(16, .semibold, .encre)
                        MoinsPlus(valeur: s.ecart.map(Textes.Equipe.ecart) ?? Textes.Equipe.heures(0), moins: Textes.Equipe.moins, plus: Textes.Equipe.plus) {
                            espace.repondre(.heures(salarie: s.id, ecart: max(-60, min(60, (s.ecart ?? 0) + $0))))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding(16)
                }
                if !s.absences.isEmpty {
                    Lignes(s.absences) { a in
                        HStack(spacing: 12) {
                            Text(Textes.Equipe.absence(a)).texte(16, .medium, .encre)
                            Spacer(minLength: 8)
                            Button { withAnimation(espace.mouvement(.glisse)) { espace.repondre(.sansAbsence(salarie: s.id, a)) } } label: {
                                Image(systemName: Icone.fermer.rawValue).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.gris).frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Textes.Equipe.retirer(a))
                        }
                        .padding(.leading, 16)
                        .padding(.trailing, 6)
                        .frame(minHeight: 54)
                    }
                }
                noter(s)
            }
            .basLibre()
        }
    }

    private func noter(_ s: Salarie) -> some View {
        let debut = du ?? espace.aujourdhui, fin = max(debut, au ?? debut), a = Absence(genre: genre, du: debut, au: fin)
        return Carte {
            VStack(alignment: .leading, spacing: 11) {
                Text(Textes.Equipe.noter).font(.titre(17)).foregroundStyle(Color.encre).accessibilityAddTraits(.isHeader)
                Segments(valeurs: Absence.Genre.allCases, choisi: $genre, nom: Textes.Equipe.court)
                ChoixJour(nom: Textes.Equipe.du, jour: Binding { debut } set: { du = $0 })
                ChoixJour(nom: Textes.Equipe.au, jour: Binding { fin } set: { au = $0 }, depuis: debut)
                if genre == .conge {
                    Text(Textes.Equipe.decompte(a.ouvrables, reste: s.conges - a.ouvrables)).texte(14.5, .regular, s.conges < a.ouvrables ? .ambreFonce : .encreDouce)
                }
                Button(Textes.Equipe.enregistrer) {
                    espace.noter(a, pour: s)
                    du = nil
                    au = nil
                }
                .buttonStyle(BoutonCarte(plein: true))
                .disabled(s.absences.contains(a))
            }
            .padding(16)
        }
    }
}

/// Les bulletins du mois : chacun se touche pour l'envoyer à la personne.
struct PageBulletins: View {
    let espace: Espace

    var body: some View {
        if let e = espace.equipe {
            Feuille {
                EnTetePage(titre: Textes.Equipe.bulletins(e.bulletins)) { espace.revenir() }
                Lignes(e.salaries) { s in
                    let f = Feuillet(titre: Textes.Equipe.bulletin(e.bulletins), sous: s.entier, pied: [.init(nom: Textes.Equipe.heuresCourt, valeur: Textes.Equipe.heures(s.heures))])
                    ShareLink(item: PapierAEnvoyer(f), preview: SharePreview(f.titre + ", " + s.entier)) {
                        HStack(spacing: 13) {
                            Initiales(salarie: s)
                            NomEtSous(nom: s.entier, sous: s.poste)
                            Spacer(minLength: 8)
                            Image(systemName: Icone.partager.rawValue).font(.system(size: 18, weight: .medium)).foregroundStyle(Color.lien)
                        }
                        .padding(.horizontal, 15)
                        .frame(minHeight: 62)
                        .contentShape(.rect)
                    }
                    .buttonStyle(BoutonLigne())
                    .accessibilityLabel(Textes.Papiers.partager(s.entier))
                }
            }
            .basLibre()
        }
    }
}

/// Embaucher : le cabinet a tout ce qu'il faut pour déclarer la personne et faire son contrat.
struct PageEmbauche: View {
    @Bindable var espace: Espace

    var body: some View {
        Feuille {
            EnTetePage(titre: Textes.Equipe.nouvelle, genre: .equipe) { espace.revenir() }
            Carte {
                VStack(alignment: .leading, spacing: 14) {
                    ChampTexte(nom: Textes.Equipe.nom, texte: $espace.embauche.nom)
                    ChampTexte(nom: Textes.Equipe.poste, texte: $espace.embauche.poste)
                    Segments(valeurs: Embauche.Contrat.allCases, choisi: $espace.embauche.contrat, nom: Textes.Equipe.contrat)
                    ChoixMoment(nom: Textes.Equipe.premierJour, moment: Binding { espace.debutEmbauche } set: { espace.embauche.debut = $0 }, depuis: espace.aujourdhui)
                }
                .padding(16)
            }
            Carte {
                VStack(alignment: .leading, spacing: 10) {
                    DeuxBouts {
                        Text(Textes.Equipe.net).texte(16, .medium, .encreDouce)
                    } droite: {
                        Text(Montant(euros: espace.embauche.net).rond).font(.titre(22)).foregroundStyle(Color.encre).monospacedDigit().contentTransition(.numericText())
                    }
                    Slider(value: Binding { Double(espace.embauche.net) } set: { espace.embauche.net = Int($0) }, in: Idee(.embaucher).bornes, step: 20) { Text(Textes.Equipe.net) }.tint(Color.marine)
                    Text(Textes.Argent.detail(Idee(.embaucher, euros: espace.embauche.net))).texte(14.5, .regular, .encreDouce)
                }
                .padding(16)
            }
            Text(Textes.Equipe.avantDeCommencer(espace.collaborateur)).texte(14, .regular, .gris).padding(.horizontal, 4)
        }
        .bas {
            Button(Textes.Equipe.envoyerA(espace.collaborateur)) { espace.envoyerEmbauche() }.buttonStyle(BoutonPrincipal()).disabled(espace.embauchePrete == nil)
        }
    }
}
