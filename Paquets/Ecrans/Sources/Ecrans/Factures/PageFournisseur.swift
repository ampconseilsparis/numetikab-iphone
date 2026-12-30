import Noyau
import SwiftUI

/// Tout ce qui manque chez un fournisseur, paiement par paiement.
struct PageFournisseur: View {
    let espace: Espace
    let id: Fournisseur.ID

    var body: some View {
        if let f = espace.fournisseur(id), let mois = espace.mois {
            let n = f.manquants.count, releve = f.nature == .releve
            Feuille {
                EnTetePage(titre: f.nom) { espace.revenir() }
                Lignes(f.paiements) { p in
                    LignePaiement(espace: espace, fournisseur: f, paiement: p, mois: mois)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(f.nature.estFeminin ? Textes.Factures.ouTrouver : Textes.Factures.ouTrouverLe).texte(15.5, .semibold, .encre)
                    Text(Typo.afficher(f.ou)).texte(15, .regular, .encreDouce).lineSpacing(3)
                }
                .padding(.horizontal, 4)
                .accessibilityElement(children: .combine)
            }
            .bas {
                if n > 0 {
                    CoteACote {
                        if releve {
                            Button(Textes.Factures.choisirFichier) { espace.choisir(.fichiers, pour: but(f)) }.buttonStyle(BoutonPrincipal())
                            Button(Textes.Factures.uneSeulePhoto) { espace.photographier(but(f)) }.buttonStyle(BoutonSecond())
                        } else {
                            Button { espace.photographier(but(f)) } label: {
                                Label { Text(n > 1 ? Textes.Factures.photos(n) : Textes.Factures.photo) } icon: {
                                    Image(systemName: Icone.photo.rawValue).foregroundStyle(Color.jaune)
                                }
                            }
                            .buttonStyle(BoutonPrincipal())
                            Button(Textes.Factures.autrement) { espace.montrer(.autrement(but(f))) }.buttonStyle(BoutonSecond())
                        }
                    }
                }
            }
        }
    }

    private func but(_ f: Fournisseur) -> Prise.But { .papier(f.manquants.first?.id) }
}

private struct LignePaiement: View {
    let espace: Espace
    let fournisseur: Fournisseur
    let paiement: Paiement
    let mois: MoisEnCours

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(titre).texte(16.5, .semibold, .encre)
                Spacer(minLength: 8)
                if let m = paiement.montant { Text(m.complet).texte(16.5, .semibold, .encre).monospacedDigit() }
            }
            .accessibilityElement(children: .combine)
            switch paiement.etat {
            case nil:
                CoteACote {
                    if fournisseur.nature == .releve {
                        Button(Textes.Factures.choisirFichier) { espace.choisir(.fichiers, pour: .papier(paiement.id)) }.buttonStyle(BoutonCarte(plein: true))
                    } else {
                        Button(Textes.Factures.uneSeulePhoto) { espace.photographier(.papier(paiement.id)) }.buttonStyle(BoutonCarte(plein: true))
                    }
                    Button(Textes.Factures.pasLa) { espace.montrer(.sansPapier(paiement.id)) }.buttonStyle(BoutonCarte())
                }
            case .recu(let papier): fait(.coche, recu(papier), .vertFonce)
            case .attend: fait(.nuage, Textes.Factures.partira(fournisseur.nature), .ambreFonce)
            case .explique(let motif):
                HStack {
                    Text(Textes.SansPapier.etat(motif, collaborateur: espace.collaborateur)).texte(15, .medium, .encreDouce)
                    Spacer(minLength: 8)
                    Button(Textes.changer) { espace.changer(paiement.id) }.buttonStyle(BoutonLien())
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }

    private var titre: String {
        if fournisseur.nature.duMois { return Textes.Envoi.duMois(fournisseur.nature, paiement.jour?.mois ?? mois.mois) }
        return paiement.jour?.long ?? Textes.Factures.nom(fournisseur.nature)
    }

    private func fait(_ icone: Icone, _ texte: String, _ couleur: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icone.rawValue).font(.system(size: 13, weight: .bold)).accessibilityHidden(true)
            Text(texte).texte(15, .medium)
        }
        .foregroundStyle(couleur)
        .frame(minHeight: 24)
    }

    private func recu(_ papier: Papier.ID) -> String {
        if let ou = espace.retrouves[paiement.id] { return Textes.Factures.retrouvee(fournisseur.nature, ou) }
        guard let quand = espace.papier(papier)?.suivi.first?.quand else { return Textes.Envoi.etape(.recue, fournisseur.nature) }
        return Textes.Factures.recue(fournisseur.nature, Textes.Envoi.quand(quand, aujourdhui: espace.aujourdhui))
    }
}

// MARK: Arrivés sans vous

struct PageSansVous: View {
    let espace: Espace

    var body: some View {
        if let mois = espace.mois {
            Feuille {
                EnTetePage(titre: Textes.Factures.sansVous) { espace.revenir() }
                Lignes(mois.sources) { s in
                    DeuxBouts {
                        NomEtSous(nom: s.nom, sous: s.sous)
                    } droite: {
                        Text(String(s.nombre)).font(.titre(20)).foregroundStyle(Color.encre)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .frame(minHeight: 60)
                    .accessibilityElement(children: .combine)
                }
                if !mois.propositions.isEmpty {
                    TitreGroupe(Textes.Factures.aussi).padding(.top, 2)
                    Lignes(mois.propositions) { p in
                        Toggle(isOn: Binding { p.acceptee } set: { espace.confier(p.id, $0) }) { NomEtSous(nom: p.nom, sous: p.sous) }
                            .tint(Color(0x0F8F82))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .frame(minHeight: 60)
                    }
                    .sensoryFeedback(.selection, trigger: mois.sansVousBientot)
                }
            }
            .bas {
                CoteACote {
                    Button { espace.photographier(.papier(nil)) } label: {
                        Label { Text(Textes.Factures.photo) } icon: { Image(systemName: Icone.photo.rawValue).foregroundStyle(Color.jaune) }
                    }
                    .buttonStyle(BoutonPrincipal())
                    Button(Textes.Factures.autrement) { espace.montrer(.autrement(.papier(nil))) }.buttonStyle(BoutonSecond())
                }
            }
        }
    }
}
