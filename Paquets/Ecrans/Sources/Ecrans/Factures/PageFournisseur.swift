import Noyau
import SwiftUI

/// Tout ce qui manque chez un fournisseur, paiement par paiement.
struct PageFournisseur: View {
    let espace: Espace
    let id: Fournisseur.ID

    var body: some View {
        if let f = espace.fournisseur(id), let mois = espace.mois {
            let n = f.manquants.count, releve = f.nature == .releve, document = f.nature == .document
            Feuille {
                EnTetePage(titre: f.nature.duMois ? Textes.Factures.genre(f) : f.nom, genre: Genre(f.nature)) { espace.revenir() }
                if n > 0, let mot = f.mot { CarteMot(titre: Textes.Factures.ecrit(espace.collaborateur), texte: mot) }
                if document {
                    DocumentDemande(espace: espace, document: f)
                } else {
                    Lignes(f.paiements) { p in
                        LignePaiement(espace: espace, fournisseur: f, paiement: p, mois: mois)
                    }
                }
                if releve {
                    if n > 0 { DepuisLaBanque(ou: f.ou) { Task { await espace.montrerOu(f.manquants.first?.jour, f) } } }
                } else if !document {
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
                            Button(Textes.Factures.choisirFichier) { espace.choisir(.fichiers, pour: but(f)) }.buttonStyle(BoutonPrincipal())
                            Button(Textes.Factures.uneSeulePhoto) { espace.photographier(but(f)) }.buttonStyle(BoutonSecond())
                        } else {
                            // Les trois à la suite, sans revenir ici entre deux.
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

/// Un relevé vient presque toujours de l'application de la banque : ce qu'il y touchera, avec les mêmes dessins.
private struct DepuisLaBanque: View {
    let ou: String
    let montrer: () -> Void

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
                .accessibilityElement(children: .combine)
                Button(Textes.Factures.ouTrouverLe, action: montrer).buttonStyle(BoutonLien())
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 8)
        }
    }

    private func pas(_ nom: String, @ViewBuilder _ dessin: () -> some View) -> some View {
        VStack(spacing: 7) {
            dessin()
            Text(nom).texte(14, .semibold, .encreDouce).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Un Kbis, une attestation : pourquoi le cabinet le demande, puis ce qu'il en est.
private struct DocumentDemande: View {
    let espace: Espace
    let document: Fournisseur

    var body: some View {
        Carte {
            VStack(alignment: .leading, spacing: 10) {
                if !document.manquants.isEmpty {
                    Text(Typo.afficher(document.ou.isEmpty ? Textes.Factures.sansExplication : document.ou)).texte(16, .regular, .encre).lineSpacing(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(document.paiements) { p in
                    OuEnEst(espace: espace, fournisseur: document, paiement: p, sous: Textes.Factures.demande(par: espace.collaborateur))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 15)
            .padding(.bottom, document.manquants.isEmpty ? 14 : 5)
        }
    }
}

/// Un paiement : quand, comment, combien. Une seule chose à toucher, s'il n'a pas le papier ; la photo est en bas, pour tous.
private struct LignePaiement: View {
    let espace: Espace
    let fournisseur: Fournisseur
    let paiement: Paiement
    let mois: MoisEnCours

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(titre).texte(16.5, .semibold, .encre)
                Spacer(minLength: 8)
                if let m = paiement.montant { Somme(montant: m) }
            }
            .accessibilityElement(children: .combine)
            OuEnEst(espace: espace, fournisseur: fournisseur, paiement: paiement, sous: sous)
        }
        .padding(.horizontal, 16)
        .padding(.top, 13)
        .padding(.bottom, paiement.etat == nil && !Motif.proposes(pour: fournisseur.nature).isEmpty ? 4 : 13)
    }

    /// « Payée par carte », ou ce que couvre un relevé.
    private var sous: String {
        if fournisseur.nature.duMois {
            return paiement.jour.map { Textes.Envoi.periode(fournisseur.nature, Jour(annee: $0.annee, mois: $0.mois, jour: 1), $0) } ?? ""
        }
        return paiement.moyen.map { Textes.Factures.payee(fournisseur.nature, $0) } ?? ""
    }

    private var titre: String {
        if fournisseur.nature.duMois { return Textes.Envoi.duMois(fournisseur.nature, paiement.jour?.mois ?? mois.mois) }
        return paiement.jour?.long ?? Textes.Factures.nom(fournisseur.nature)
    }
}

/// Il manque, il est là, il attend le réseau, ou le client a dit pourquoi il ne l'a pas.
private struct OuEnEst: View {
    let espace: Espace
    let fournisseur: Fournisseur
    let paiement: Paiement
    let sous: String

    var body: some View {
        switch paiement.etat {
        case nil:
            HStack {
                Text(sous).texte(14.5, .regular, .gris)
                Spacer(minLength: 8)
                // Le relevé de la banque est obligatoire : il n'y a rien à répondre à sa place.
                // Et s'en passer se décide par la personne qui dirige, pas par celle qui envoie les factures.
                if espace.voitTout, !Motif.proposes(pour: fournisseur.nature).isEmpty {
                    Button(Textes.Factures.pasLa) { espace.montrer(.sansPapier(paiement.id)) }.buttonStyle(BoutonLien())
                }
            }
        case .recu(let papier): fait(.coche, recu(papier), .vertFonce).padding(.top, 4)
        case .attend: fait(.nuage, Textes.Factures.partira(fournisseur.nature), .ambreFonce).padding(.top, 4)
        case .explique(let motif):
            HStack {
                Text(Textes.SansPapier.etat(motif, fournisseur.nature, collaborateur: espace.collaborateur)).texte(15, .medium, .encreDouce)
                Spacer(minLength: 8)
                if espace.voitTout { Button(Textes.changer) { espace.changer(paiement.id) }.buttonStyle(BoutonLien()) }
            }
        }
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
                BasPhoto(espace: espace)
            }
        }
    }
}
