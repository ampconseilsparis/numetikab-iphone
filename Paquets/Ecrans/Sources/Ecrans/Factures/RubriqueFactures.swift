import Noyau
import SwiftUI

/// La première rubrique : ce qui manque d'un côté, ce qui est arrivé de l'autre.
struct RubriqueFactures: View {
    @Bindable var espace: Espace

    var body: some View {
        Feuille {
            if espace.mois != nil || !espace.papiers.isEmpty {
                ChoixADeux([(.aEnvoyer, Textes.Factures.aEnvoyer), (.dejaLa, Textes.Factures.dejaLa)], $espace.volet)
            }
            if espace.attendent > 0 { AttendReseau(combien: espace.attendent) }
            switch espace.volet {
            case .aEnvoyer: AEnvoyer(espace: espace)
            case .dejaLa: DejaLa(espace: espace)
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

// MARK: À envoyer

private struct AEnvoyer: View {
    let espace: Espace

    var body: some View {
        if let mois = espace.mois {
            if mois.reste > 0 {
                // Un titre seulement s'il y a les deux : seule, la liste parle d'elle-même.
                let duMois = mois.duMois, achats = mois.achats, lesDeux = !duMois.isEmpty && !achats.isEmpty
                if !duMois.isEmpty { groupe(lesDeux ? Textes.Factures.chaqueMois : nil, duMois, mois.mois) }
                if !achats.isEmpty { groupe(lesDeux ? Textes.Factures.vosAchats : nil, achats, mois.mois) }
            } else if mois.fini {
                CarteSuite(mois: mois, collaborateur: espace.collaborateur)
            }
            if let bilan = espace.bilan { CarteBilan(bilan: bilan) { espace.ouvrir(.annee) } }
            if let question = mois.question { CarteQuestion(question: question) { espace.repondre(question: $0) } }
            if mois.fini { Recents(espace: espace) }
            reglages(mois)
            if let verifie = espace.accueil?.verifie {
                Text(espace.reseau ? Textes.Factures.verifiee(verifie, aujourdhui: espace.aujourdhui) : Textes.Factures.listeDu(verifie, aujourdhui: espace.aujourdhui))
                    .texte(13.5, .regular, .gris)
                    .padding(.leading, 4)
            }
        } else if espace.etat == .pret {
            CarteVide(titre: Textes.Factures.videTitre, texte: Textes.Factures.vide(espace.collaborateur))
            if let bilan = espace.bilan { CarteBilan(bilan: bilan) { espace.ouvrir(.annee) } }
        }
    }

    @ViewBuilder private func groupe(_ titre: String?, _ lignes: [Fournisseur], _ mois: Int) -> some View {
        if let titre { TitreGroupe(titre).padding(.top, 2).padding(.bottom, -5) }
        Lignes(lignes) { f in
            LigneFournisseur(fournisseur: f, mois: mois) { espace.ouvrir(.fournisseur(f.id)) }
        }
    }

    private func reglages(_ mois: MoisEnCours) -> some View {
        Carte {
            LigneReglage(icone: .sansVous, nom: Textes.Factures.sansVous, valeur: Textes.Factures.sansVousNombre(mois.sansVous)) { espace.ouvrir(.sansVous) }
            Trait()
            LigneReglage(icone: .cloche, nom: Textes.Factures.rappel, valeur: Textes.Rappels.nom(espace.rappel)) { espace.montrer(.rappel) }
        }
    }
}

private struct LigneFournisseur: View {
    let fournisseur: Fournisseur
    let mois: Int
    let ouvrir: () -> Void

    var body: some View {
        Button(action: ouvrir) {
            HStack(spacing: 13) {
                IconePapier(genre: .manque(fournisseur.manquants.count), releve: fournisseur.nature == .releve)
                DeuxBouts {
                    NomEtSous(nom: fournisseur.nom, sous: Textes.Factures.resume(fournisseur, mois: mois))
                } droite: {
                    if let m = fournisseur.montantManquant { Text(m.complet).texte(16, .semibold, .encre).monospacedDigit() }
                }
                Chevron()
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 9)
            .frame(minHeight: 63)
        }
        .buttonStyle(BoutonLigne())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Une ligne qui mène à un réglage : son icône, son nom, sa valeur.
struct LigneReglage: View {
    let icone: Icone
    let nom: String
    var valeur = ""
    let ouvrir: () -> Void

    var body: some View {
        Button(action: ouvrir) {
            HStack(spacing: 13) {
                Pastille(icone: icone.rawValue, cote: 36)
                DeuxBouts {
                    Text(nom).texte(15.5, .semibold, .encre).multilineTextAlignment(.leading)
                } droite: {
                    if !valeur.isEmpty { Text(valeur).texte(14, .regular, .gris) }
                }
                Chevron()
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 8)
            .frame(minHeight: 56)
        }
        .buttonStyle(BoutonLigne())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Le mois est complet : ce qui se passe maintenant, sans le client.
private struct CarteSuite: View {
    let mois: MoisEnCours
    let collaborateur: String

    var body: some View {
        Carte {
            VStack(alignment: .leading, spacing: 5) {
                Text(Textes.Factures.suite(collaborateur)).font(.titre(18.5)).foregroundStyle(Color.encre)
                Text(mois.tvaLe.map { Textes.Factures.tva(mois: mois.mois, le: $0) } ?? Textes.Factures.complet(mois: mois.mois))
                    .texte(15.5, .regular, .encreDouce).lineSpacing(3)
                if let suite = Textes.Factures.prochaine(mois) { Text(suite).texte(15.5, .regular, .encreDouce).lineSpacing(3).padding(.top, 4) }
            }
            .padding(18)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Une carte seule, quand il n'y a encore rien.
struct CarteVide: View {
    let titre: String
    let texte: String

    var body: some View {
        Carte {
            VStack(alignment: .leading, spacing: 5) {
                Text(titre).font(.titre(18.5)).foregroundStyle(Color.encre)
                Text(texte).texte(15.5, .regular, .encreDouce).lineSpacing(3)
            }
            .padding(18)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct AttendReseau: View {
    let combien: Int

    var body: some View {
        HStack(spacing: 13) {
            Pastille(icone: Icone.nuage.rawValue, cote: 40, fond: .ambreClair, encre: .ambreFonce)
            NomEtSous(nom: Textes.Factures.attendReseau(combien), sous: combien > 1 ? Textes.Factures.partiraSeul : Textes.Factures.partiraSeulUn, couleur: .encreDouce)
            Spacer(minLength: 0)
        }
        .padding(13)
        .background(Color.ambrePale, in: .rect(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
}

/// Un paiement que le cabinet ne sait pas classer : une question, quatre réponses.
private struct CarteQuestion: View {
    let question: Question
    let repondre: (String?) -> Void

    var body: some View {
        Carte {
            if let reponse = question.reponse {
                DeuxBouts {
                    NomEtSous(nom: question.court, sous: reponse)
                } droite: {
                    Button(Textes.changer) { repondre(nil) }.buttonStyle(BoutonLien())
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            } else {
                VStack(alignment: .leading, spacing: 13) {
                    Text(Typo.afficher(question.texte)).texte(16.5, .semibold, .encre).lineSpacing(2)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible())], spacing: 9) {
                        ForEach(question.choix, id: \.self) { c in
                            Button(Typo.afficher(c)) { repondre(c) }.buttonStyle(BoutonCarte(plein: true))
                        }
                    }
                }
                .padding(16)
            }
        }
    }
}

// MARK: Déjà là

/// Ce qui vient d'arriver, une fois le mois complet.
private struct Recents: View {
    let espace: Espace

    var body: some View {
        let du = espace.papiers.filter { $0.arrivee == espace.aujourdhui }
        if !du.isEmpty {
            TitreGroupe(Textes.Factures.aujourdhui)
            Lignes(du) { p in LignePapier(papier: p) { espace.eclairer(.papier(p.id)) } }
        }
    }
}

private struct DejaLa: View {
    @Bindable var espace: Espace

    var body: some View {
        if espace.papiers.isEmpty {
            CarteVide(titre: Textes.Factures.videRecu, texte: Textes.Factures.videRecuSous)
        } else {
            ChampRecherche(invite: Textes.Factures.chercher, texte: $espace.recherche)
            let groupes = Groupe.ranger(espace.trouves, aujourdhui: espace.aujourdhui)
            if groupes.isEmpty { Text(Textes.Factures.rienTrouve).texte(15, .regular, .gris).padding(.leading, 4) }
            ForEach(groupes) { g in
                TitreGroupe(g.nom)
                Lignes(g.papiers) { p in LignePapier(papier: p) { espace.eclairer(.papier(p.id)) } }
            }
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
                IconePapier(genre: fini ? .fini : .recu, releve: papier.nature == .releve)
                DeuxBouts {
                    NomEtSous(nom: papier.fournisseur, sous: Textes.Factures.sousPapier(papier))
                } droite: {
                    VStack(alignment: taille.isAccessibilitySize ? .leading : .trailing, spacing: 1) {
                        if let m = papier.montant { Text(m.complet).texte(16, .semibold, .encre).monospacedDigit() }
                        Text(papier.etat ?? Textes.Envoi.etape(papier.etape, papier.nature)).texte(13.5, .medium, fini ? .vertFonce : .lien)
                            .contentTransition(.opacity)
                    }
                }
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 8)
            .frame(minHeight: 61)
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
