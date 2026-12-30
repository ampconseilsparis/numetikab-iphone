import Foundation
import Noyau
import SwiftUI

/// « Et si… » : se verser de l'argent, acheter, embaucher. La courbe et le robot répondent pendant que le doigt glisse.
struct PageEtSi: View {
    @Bindable var espace: Espace

    var body: some View {
        if let a = espace.argent {
            let i = espace.idee
            Feuille {
                EnTetePage(titre: Textes.Argent.idee(i.genre)) { espace.revenir() }
                Segments(valeurs: Idee.Genre.allCases, choisi: Binding { i.genre } set: { espace.envisager($0) }, nom: Textes.Argent.idee)
                Carte {
                    VStack(alignment: .leading, spacing: 12) {
                        DeuxBouts {
                            Text(Textes.Argent.objet(i.genre)).texte(16, .medium, .encreDouce)
                        } droite: {
                            Text(Montant(euros: i.euros).rond).font(.titre(24)).foregroundStyle(Color.encre).monospacedDigit().contentTransition(.numericText())
                        }
                        Slider(value: Binding { Double(espace.idee.euros) } set: { espace.idee.euros = Int($0) }, in: i.bornes, step: i.pas) { Text(Textes.Argent.objet(i.genre)) }
                            .tint(Color.marine)
                        if i.genre == .acheter {
                            Segments(valeurs: [false, true], choisi: $espace.idee.pret) { $0 ? Textes.Argent.aCredit : Textes.Argent.enUneFois }
                        }
                        Text(Textes.Argent.detail(i)).texte(14.5, .regular, .encreDouce)
                        let avant = Prevision(a, aujourdhui: espace.aujourdhui)
                        Courbe(prevision: Prevision(a, aujourdhui: espace.aujourdhui, avec: i), avant: avant)
                        Text(Textes.Argent.estimation(avant)).texte(13.5, .regular, .gris)
                    }
                    .padding(16)
                }
            }
            .bas { Button(Textes.Argent.enParler(espace.collaborateur)) { espace.poser(Textes.Argent.question(i)) }.buttonStyle(BoutonPrincipal()) }
        }
    }
}

/// Sur 100 € de ventes, où va l'argent, et ce qui a augmenté.
struct PageVotreMois: View {
    let espace: Espace

    var body: some View {
        if let b = espace.argent?.bilanDuMois {
            Feuille {
                EnTetePage(titre: Textes.Argent.leMois(b.mois)) { espace.revenir() }
                Carte {
                    VStack(alignment: .leading, spacing: 13) {
                        Text(Textes.Argent.surCent).font(.titre(17)).foregroundStyle(Color.encre).accessibilityAddTraits(.isHeader)
                        ForEach(b.parts) { Barre(part: $0, sur: max(40, b.parts.map { max($0.vous, $0.autres) }.max() ?? 40)) }
                        Text(Textes.Argent.comparaison(b.autres)).texte(13.5, .regular, .gris)
                    }
                    .padding(16)
                }
                if !b.hausses.isEmpty {
                    Carte {
                        Text(Textes.Argent.hausses).font(.titre(17)).foregroundStyle(Color.encre).padding(.horizontal, 16).frame(minHeight: 50).accessibilityAddTraits(.isHeader)
                        ForEach(b.hausses) { h in
                            Trait()
                            DeuxBouts { NomEtSous(nom: h.nom, sous: h.detail) } droite: { Text(Textes.Argent.pourcent(h.pourcent)).texte(16, .semibold, .ambreFonce).monospacedDigit() }
                                .padding(.horizontal, 16).padding(.vertical, 9).frame(minHeight: 58)
                                .accessibilityElement(children: .combine)
                        }
                    }
                }
                if let m = espace.mois, !m.fini {
                    Carte {
                        LigneGenre(genre: .achat, nom: Textes.Factures.rubrique, sous: Textes.Argent.pasEncore(m.mois)) {
                            withAnimation(espace.mouvement(.glisse)) { espace.onglet = .factures }
                        }
                    }
                }
            }
            .basLibre()
        }
    }
}

private struct Barre: View {
    let part: Part
    let sur: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            DeuxBouts {
                Text(part.nom).texte(15.5, part.reste == true ? .semibold : .regular, .encre)
            } droite: {
                Text(Montant(euros: part.vous).rond).texte(15.5, .semibold, .encre).monospacedDigit()
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.bleuPale)
                    UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4).fill(part.reste == true ? Genre.vente.couleur : Genre.banque.couleur)
                        .frame(width: g.size.width * CGFloat(part.vous) / CGFloat(sur))
                    Rectangle().fill(Color.encre).frame(width: 2, height: 16).offset(x: g.size.width * CGFloat(part.autres) / CGFloat(sur) - 1)
                }
            }
            .frame(height: 10)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Textes.Argent.partLue(part))
    }
}

/// Une facture en quatre réponses.
struct PageFacture: View {
    @Bindable var espace: Espace
    @State private var tous = false

    var body: some View {
        let clients = espace.argent?.clients ?? [], montres = tous || clients.count <= 6 ? clients : Array(clients.prefix(5))
        Feuille {
            EnTetePage(titre: Textes.Argent.nouvelleFacture, genre: .vente) { espace.revenir() }
            Carte {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Textes.Argent.client).texte(15, .semibold, .encreDouce)
                    ForEach(montres) { c in
                        Rond(texte: c.nom, coche: !espace.facture.nouveau && espace.facture.client == c.id) {
                            espace.facture.client = c.id
                            espace.facture.nouveau = false
                        }
                    }
                    if montres.count < clients.count {
                        Button(Textes.Argent.autresClients(clients.count - montres.count)) { withAnimation(.bref) { tous = true } }.buttonStyle(BoutonLien())
                    }
                    if !clients.isEmpty {
                        Rond(texte: Textes.Argent.nouveauClient, coche: espace.facture.nouveau) { withAnimation(.bref) { espace.facture.nouveau = true } }
                    }
                    if espace.clientNouveau || espace.clientSansMail {
                        VStack(alignment: .leading, spacing: 12) {
                            if espace.clientNouveau { ChampTexte(nom: Textes.Argent.nomDuClient, texte: $espace.facture.nom) }
                            ChampTexte(nom: Textes.Argent.mailDuClient, texte: $espace.facture.mail, clavier: .emailAddress)
                            if espace.mailIncomplet { Text(Textes.Argent.mailIncomplet).texte(13.5, .medium, .ambreFonce) }
                        }
                        .padding(.top, 6)
                    }
                }
                .padding(16)
            }
            Carte {
                VStack(alignment: .leading, spacing: 14) {
                    ChampTexte(nom: Textes.Argent.objetFacture, texte: $espace.facture.objet)
                    ChampSomme(nom: Textes.Argent.montantTTC, montant: $espace.facture.montant)
                    VStack(alignment: .leading, spacing: 7) {
                        Text(Textes.Argent.tauxTVA).texte(15, .semibold, .encreDouce)
                        Segments(valeurs: FactureFaite.lesTaux, choisi: $espace.facture.taux, nom: Textes.Argent.taux)
                    }
                    ChoixJour(nom: Textes.Argent.aPayerAvant, jour: Binding { espace.facture.avant ?? espace.aujourdhui.plus(30) } set: { espace.facture.avant = $0 }, depuis: espace.aujourdhui)
                }
                .padding(16)
            }
        }
        .bas {
            Button(Textes.Argent.voirFacture) { espace.eclairer(.facture) }.buttonStyle(BoutonPrincipal()).disabled(espace.facturePrete == nil)
        }
    }
}

/// Ce que la personne a payé elle-même pour la société.
struct PageAvances: View {
    @Bindable var espace: Espace

    var body: some View {
        if let a = espace.argent {
            Feuille {
                EnTetePage(titre: Textes.Argent.titreAvances) { espace.revenir() }
                if !a.avances.isEmpty {
                    Lignes(a.avances.reversed()) { v in
                        LigneGenre(genre: v.kilometres == nil ? .achat : .courrier, nom: v.nom, sous: v.remboursee == true ? Textes.Argent.rembourse : v.sous, ouvrir: nil, droite: { Somme(montant: v.montant, couleur: v.remboursee == true ? .gris : .encre) })
                    }
                }
                Carte {
                    VStack(alignment: .leading, spacing: 13) {
                        Text(Textes.Argent.unTicket).font(.titre(17)).foregroundStyle(Color.encre).accessibilityAddTraits(.isHeader)
                        ChampTexte(nom: Textes.Argent.nomTicket, texte: $espace.avance.nom)
                        ChampSomme(nom: Textes.Argent.montant, montant: $espace.avance.montant)
                        Button(Textes.Argent.ajouter) { espace.ajouterTicket() }.buttonStyle(BoutonCarte(plein: true))
                            .disabled(espace.avance.nom.isEmpty || espace.avance.montant == nil)
                    }
                    .padding(16)
                }
                Carte {
                    VStack(alignment: .leading, spacing: 13) {
                        DeuxBouts {
                            Text(Textes.Argent.unTrajet).font(.titre(17)).foregroundStyle(Color.encre)
                        } droite: {
                            if a.trajet != nil, let km = espace.kilometres { Text(Textes.Argent.kilometres(km)).texte(15, .medium, .encreDouce).monospacedDigit() }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                        DeuxBouts {
                            Text(Textes.Argent.bareme).texte(15, .regular, .encreDouce)
                        } droite: {
                            Text(a.indemnite(espace.kilometres ?? 0).complet).texte(16, .semibold, .encre).monospacedDigit()
                        }
                        if a.trajet == nil {
                            ChampTexte(nom: Textes.Argent.vosKilometres, texte: $espace.avance.kilometres, clavier: .numberPad)
                        } else {
                            MoinsPlus(valeur: Textes.Argent.trajets(espace.avance.trajets), moins: Textes.Argent.trajetDeMoins, plus: Textes.Argent.trajetDePlus) {
                                espace.avance.trajets = max(1, min(60, espace.avance.trajets + $0))
                            }
                            .frame(maxWidth: .infinity)
                        }
                        Button(Textes.Argent.ajouter) { espace.ajouterTrajets() }.buttonStyle(BoutonCarte(plein: true)).disabled(espace.kilometres == nil)
                    }
                    .padding(16)
                }
            }
            .bas {
                CoteACote {
                    if a.du > .zero {
                        Button(Textes.Argent.meRembourser) { espace.seRembourser() }.buttonStyle(BoutonPrincipal())
                    }
                    Button { espace.photographier(.papier(nil)) } label: { Label(Textes.Argent.photoTicket, systemImage: Icone.photo.rawValue) }.buttonStyle(BoutonSecond(large: a.du <= .zero))
                }
            }
        }
    }
}

/// La facture sous la lampe, avant de la demander au cabinet.
struct SceneFacture: View {
    let espace: Espace
    let facture: FactureFaite

    var body: some View {
        Scene {
            PapierEclaire(feuillet: Feuillet(facture, de: espace.societe?.nom ?? ""), lumiere: .lu)
        } panneau: {
            PanneauBas {
                TitreLu(nom: facture.client.nom, montant: facture.montant.complet, sous: facture.objet).padding(.bottom, 12)
                LigneDetail(nom: Textes.Argent.horsTaxe, valeur: facture.horsTaxe.complet)
                LigneDetail(nom: Textes.Argent.tauxTVA + " " + Textes.Argent.taux(facture.taux), valeur: facture.tva.complet)
                LigneDetail(nom: Textes.Argent.aPayerAvant, valeur: facture.avant.complet)
            } boutons: {
                CoteACote {
                    Button(Textes.Argent.modifier) { espace.eteindre() }.buttonStyle(BoutonSecond())
                    Button(Textes.Argent.demanderFacture(espace.collaborateur)) { espace.envoyerFacture() }.buttonStyle(BoutonPrincipal())
                }
            }
        }
    }
}

extension Feuillet {
    init(_ f: FactureFaite, de societe: String) {
        self.init(titre: societe, sous: Textes.Argent.pour(f.client.nom), pied: [Ligne(nom: Textes.Argent.horsTaxe, valeur: f.horsTaxe.complet), Ligne(nom: Textes.Argent.tauxTVA, valeur: f.tva.complet), Ligne(nom: Textes.Argent.totalAPayer, valeur: f.montant.complet)])
    }
}
