import Noyau
import SwiftUI

/// La première rubrique, la plus importante : ce que le client doit encore envoyer, rangé par genre de papier.
struct RubriqueFactures: View {
    let espace: Espace

    var body: some View {
        Feuille {
            if espace.attendent > 0 { AttendReseau(combien: espace.attendent) }
            if let mois = espace.mois {
                if mois.reste > 0 {
                    // Quelqu'un l'attend : il passe devant.
                    if !mois.documents.isEmpty {
                        Lignes(mois.documents) { f in
                            LigneGenre(genre: .document, nom: f.nom, sous: Textes.Factures.pourquoi(f, espace.collaborateur)) { espace.ouvrir(.fournisseur(f.id)) }
                        }
                    }
                    if !mois.duMois.isEmpty {
                        Lignes(mois.duMois) { f in
                            LigneGenre(genre: Genre(f.nature), nom: Textes.Factures.genre(f), sous: Textes.Factures.sous(f, mois: mois.mois)) { espace.ouvrir(.fournisseur(f.id)) }
                        }
                    }
                    if !mois.achats.isEmpty { CarteAchats(espace: espace, achats: mois.achats, mois: mois.mois) }
                } else if mois.vide {
                    if !resteLAnnee { CarteVide(titre: Textes.Factures.videTitre, texte: Textes.Factures.prochaine(mois) ?? Textes.Factures.vide(espace.collaborateur)) }
                } else if mois.fini {
                    CarteSuite(mois: mois, espace: espace)
                }
                if let question = mois.question { CarteQuestion(question: question) { espace.repondre(question: $0) } }
                if mois.fini { Recents(espace: espace) }
            } else if espace.etat == .pret, !resteLAnnee {
                CarteVide(titre: Textes.Factures.videTitre, texte: Textes.Factures.vide(espace.collaborateur))
            }
            aussi
            if resteLAnnee, let mois = espace.mois, mois.vide, let suite = Textes.Factures.prochaine(mois) {
                Text(suite).texte(13.5, .regular, .gris).padding(.leading, 4)
            }
            if !espace.reseau, let verifie = espace.accueil?.verifie {
                Text(Textes.Factures.listeDu(verifie, aujourdhui: espace.aujourdhui)).texte(13.5, .regular, .gris).padding(.leading, 4)
            }
        }
        .bas { BasPhoto(espace: espace) }
    }

    /// L'année attend encore quelque chose de lui : on ne lui dit pas « Rien à envoyer ».
    private var resteLAnnee: Bool { espace.bilan.map { !$0.fini } ?? false }

    /// Ce qui est déjà arrivé, et l'année.
    @ViewBuilder private var aussi: some View {
        let la = espace.mois != nil || !espace.papiers.isEmpty
        if la || espace.bilan != nil {
            Carte {
                if la {
                    LigneGenre(genre: .deja, nom: espace.mois.map { Textes.Factures.dejaLa($0.recus) } ?? Textes.Factures.dejaLa,
                               sous: espace.mois.map { Textes.Factures.dontSansVous($0.sansVous) } ?? "") { espace.ouvrir(.dejaLa) }
                }
                if la, espace.bilan != nil { Trait() }
                if let b = espace.bilan {
                    LigneGenre(genre: .societe, nom: Textes.Bilan.titre(b.annee), sous: Textes.Bilan.sous(b)) { espace.ouvrir(.annee) }
                }
            }
        }
    }
}

/// « Prendre une photo », et toutes les autres façons d'envoyer.
struct BasPhoto: View {
    let espace: Espace

    var body: some View {
        CoteACote {
            Button { espace.photographier(.papier(nil)) } label: {
                Label { Text(Textes.Factures.photo) } icon: { Image(systemName: Icone.photo.rawValue).foregroundStyle(Color.jaune) }
            }
            .buttonStyle(BoutonPrincipal())
            Button(Textes.Factures.autrement) { espace.montrer(.autrement(.papier(nil))) }.buttonStyle(BoutonSecond())
        }
    }
}

/// Toutes les factures d'achat ensemble : combien, pour quel montant, puis chaque fournisseur, le plus gros d'abord.
private struct CarteAchats: View {
    let espace: Espace
    let achats: [Fournisseur]
    let mois: Int
    @State private var tout = false

    /// Au-delà, la liste se déplie.
    private static let places = 5

    var body: some View {
        let ranges = achats.sorted { ($0.montantManquant ?? .zero).centimes > ($1.montantManquant ?? .zero).centimes }
        // Une seule de plus ne se cache pas : la ligne « Voir » prendrait sa place.
        let montres = tout || ranges.count <= Self.places + 1 ? ranges : Array(ranges.prefix(Self.places))
        let total = achats.compactMap(\.montantManquant).reduce(Montant.zero, +)
        Carte {
            LigneGenre(genre: .achat, nom: Textes.Factures.achats(achats.reduce(0) { $0 + $1.manquants.count }), sous: "", droite: { Somme(montant: total) })
                .accessibilityAddTraits(.isHeader)
            ForEach(montres) { f in
                TraitDecale()
                LigneFournisseur(fournisseur: f, mois: mois) { espace.ouvrir(.fournisseur(f.id)) }
            }
            if montres.count < ranges.count {
                TraitDecale()
                Button(Textes.Factures.voirAutres(ranges.count - montres.count)) { withAnimation(espace.mouvement(.glisse)) { tout = true } }
                    .buttonStyle(BoutonLien())
                    .padding(.leading, 70)
                    .frame(minHeight: 48)
            }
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
                NomMontantSous(nom: fournisseur.nom, sous: Textes.Factures.sous(fournisseur, mois: mois)) {
                    if let m = fournisseur.montantManquant { Somme(montant: m) }
                }
                Chevron()
            }
            .padding(.leading, 70)
            .padding(.trailing, 15)
            .padding(.vertical, 9)
            .frame(minHeight: 60)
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
    let espace: Espace

    private var tva: String {
        if let e = espace.gestion?.argent?.prochaineTva { return Textes.Factures.tva(e, previent: espace.previent(e.jour)) }
        return mois.tvaLe.map(Textes.Factures.declaration) ?? Textes.Factures.complet(mois: mois.mois)
    }

    var body: some View {
        Carte {
            VStack(alignment: .leading, spacing: 5) {
                Text(Textes.Factures.suite(espace.collaborateur)).font(.titre(18.5)).foregroundStyle(Color.encre)
                Text(tva).texte(15.5, .regular, .encreDouce).lineSpacing(3)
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
