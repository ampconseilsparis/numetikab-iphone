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
                if releve {
                    if n > 0 { DepuisLaBanque(ou: f.ou) }
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(f.nature.estFeminin ? Textes.Factures.ouTrouver : Textes.Factures.ouTrouverLe).texte(15.5, .semibold, .encre)
                        Text(Typo.afficher(f.ou)).texte(15, .regular, .encreDouce).lineSpacing(3)
                    }
                    .padding(.horizontal, 4)
                    .accessibilityElement(children: .combine)
                }
            }
            .bas {
                if n > 0 {
                    CoteACote {
                        if releve {
                            Button(Textes.Factures.choisirFichier) { espace.choisir(.fichiers, pour: but(f)) }.buttonStyle(BoutonSecond(large: true))
                            Button(Textes.Factures.uneSeulePhoto) { espace.photographier(but(f)) }.buttonStyle(BoutonSecond())
                        } else {
                            // Les trois à la suite, sans revenir ici entre deux.
                            Button { espace.photographier(but(f), n > 1 ? .rafale : nil) } label: {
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

/// Un relevé vient presque toujours de l'application de la banque : ce qu'il y touchera, avec les mêmes dessins.
private struct DepuisLaBanque: View {
    let ou: String

    var body: some View {
        Carte {
            VStack(spacing: 17) {
                Text(Typo.afficher(ou)).texte(15.5, .medium, .encre).lineSpacing(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .top, spacing: 0) {
                    pas(Textes.Factures.leReleve) { Pastille(icone: Icone.fichier.rawValue, cote: 52) }
                    pas(Textes.Partage.partager) { Pastille(icone: Icone.partager.rawValue, cote: 52) }
                    pas(Textes.application) { IconeNumetiKab(cote: 52) }
                }
                .background(alignment: .top) {
                    GeometryReader { g in Color(0xDCE3F2).frame(width: g.size.width * 2 / 3, height: 3).offset(x: g.size.width / 6, y: 24.5) }
                }
                .dynamicTypeSize(...(.xxxLarge))
            }
            .padding(16)
        }
        .accessibilityElement(children: .combine)
    }

    private func pas(_ nom: String, @ViewBuilder _ dessin: () -> some View) -> some View {
        VStack(spacing: 7) {
            dessin()
            Text(nom).texte(14, .semibold, .encreDouce).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct LignePaiement: View {
    let espace: Espace
    let fournisseur: Fournisseur
    let paiement: Paiement
    let mois: MoisEnCours

    var body: some View {
        // Le relevé se partage depuis la banque : sa ligne n'a rien à prendre.
        let partage = fournisseur.nature == .releve && paiement.etat == nil
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(titre).texte(16.5, .semibold, .encre)
                Spacer(minLength: 8)
                if let m = paiement.montant { Text(m.complet).texte(16.5, .semibold, .encre).monospacedDigit() }
                if partage { Button(Textes.Factures.pasLa) { espace.montrer(.sansPapier(paiement.id)) }.buttonStyle(BoutonLien()) }
            }
            .accessibilityElement(children: partage ? .contain : .combine)
            switch paiement.etat {
            case nil:
                if !partage {
                    CoteACote {
                        Button(Textes.Factures.uneSeulePhoto) { espace.photographier(.papier(paiement.id)) }.buttonStyle(BoutonCarte(plein: true))
                        Button(Textes.Factures.pasLa) { espace.montrer(.sansPapier(paiement.id)) }.buttonStyle(BoutonCarte())
                    }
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
        .padding(.vertical, partage ? 5 : 13)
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
