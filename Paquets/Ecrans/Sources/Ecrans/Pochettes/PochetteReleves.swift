import Noyau
import SwiftUI

/// Le relevé de la banque et le ticket Z de la caisse : un grand bon par papier du mois. Dessous, ceux des mois d'avant.
struct PochetteReleves: View {
    let espace: Espace

    var body: some View {
        let dus = attendus, vieux = avant(sauf: dus)
        Defile {
            VStack(spacing: 12) {
                if dus.isEmpty, espace.etat == .pret {
                    Text(Textes.Accueil.rienDuMois).texte(17, .medium, .white).lineSpacing(3)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(dus) { a in Bon(espace: espace, fournisseur: a.fournisseur, paiement: a.paiement) }
                if !vieux.isEmpty {
                    TitrePoche(texte: Textes.Accueil.moisDAvant, encre: .white).padding(.top, 8)
                    MoisDAvant(papiers: vieux, aujourdhui: espace.aujourdhui) { espace.eclairer(.papier($0)) }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 22)
        }
    }

    private struct Attendu: Identifiable {
        let fournisseur: Fournisseur
        let paiement: Paiement
        var id: Paiement.ID { paiement.id }
    }

    /// Le relevé d'abord, puis le ticket Z. Un bon arrivé garde sa place.
    private var attendus: [Attendu] {
        let dus = (espace.mois?.fournisseurs ?? []).filter(\.nature.duMois)
        return (dus.filter { $0.nature == .releve } + dus.filter { $0.nature != .releve }).flatMap { f in f.paiements.map { Attendu(fournisseur: f, paiement: $0) } }
    }

    /// Ceux qui sont déjà là, du plus récent au plus ancien, sans ceux du mois montrés au-dessus.
    private func avant(sauf attendus: [Attendu]) -> [Papier] {
        let montres = Set(attendus.compactMap { a -> Papier.ID? in
            if case .recu(let id)? = a.paiement.etat { id } else { nil }
        })
        return espace.papiers.filter { $0.nature.duMois && !montres.contains($0.id) }.sorted { $0.jour > $1.jour }
    }
}

// MARK: Un bon

/// En pointillés tant qu'il manque, blanc avec sa vignette une fois arrivé.
private struct Bon: View {
    let espace: Espace
    let fournisseur: Fournisseur
    let paiement: Paiement

    private var papier: Papier? { if case .recu(let id)? = paiement.etat { espace.papier(id) } else { nil } }
    /// Il l'a envoyé : reçu, ou en route.
    private var arrive: Bool {
        switch paiement.etat {
        case .recu, .attend: true
        case .explique, nil: false
        }
    }

    var body: some View {
        if let papier {
            Button { espace.eclairer(.papier(papier.id)) } label: { blanc }
                .buttonStyle(BoutonDoux())
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
        } else if arrive {
            blanc.accessibilityElement(children: .combine)
        } else {
            pointille
        }
    }

    private var blanc: some View {
        HStack(spacing: 14) {
            DessinPapier(fournisseur.nature, nom: fournisseur.nom, jour: paiement.jour, montant: papier?.montant, largeur: 62)
            VStack(alignment: .leading, spacing: 3) {
                nom
                MotRecu(texte: espace.suite(paiement.etat, fournisseur.nature, de: paiement.id) ?? "").padding(.top, 3)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.encre)
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: .rect(cornerRadius: 24))
        .contentShape(.rect(cornerRadius: 24))
    }

    private var pointille: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                DessinNature(fournisseur.nature, nom: fournisseur.nom, cote: 70)
                    .frame(width: 84, height: 84)
                    .background(AFaire(quoi: .papiers(fournisseur)).habit.ciel, in: .rect(cornerRadius: 19))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    nom
                    if paiement.estExplique { Text(Textes.Accueil.vousNeLavezPas).texte(16, .semibold).padding(.top, 3) }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            // Le cabinet le redemande : il dit pourquoi.
            if !paiement.estExplique, let mot = fournisseur.mot { Text(Typo.afficher(mot)).texte(16, .medium).lineSpacing(2).padding(.horizontal, 3) }
            boutons
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 13)
        .padding(.top, 13)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(0x04126E).opacity(0.24), in: .rect(cornerRadius: 24))
        .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.85), style: StrokeStyle(lineWidth: 2.5, dash: [8, 6])) }
    }

    /// « Relevé de décembre », et de quelle banque.
    private var titre: String { Textes.Envoi.duMois(fournisseur.nature, paiement.jour?.mois ?? espace.mois?.mois ?? espace.aujourdhui.mois) }

    @ViewBuilder private var nom: some View {
        Text(titre).texte(20, .bold)
        Text(fournisseur.nature == .releve ? Typo.afficher(fournisseur.nom) : Textes.Accueil.caisse(fournisseur.nom, paiement.jour)).texte(16)
    }

    // MARK: Ses boutons

    @ViewBuilder private var boutons: some View {
        let but = Prise.But.papier(paiement.id)
        if paiement.estExplique {
            if espace.voitTout { Button(Textes.changer) { espace.changer(paiement.id) }.buttonStyle(BoutonPoche.cerne).accessibilityHint(titre) }
        } else if fournisseur.nature == .releve {
            BoutonsPoche(parts: [1.5, 1]) {
                Button(Textes.Accueil.choisirPdf) { espace.choisir(.fichiers, pour: but) }.buttonStyle(BoutonPoche.blanc).accessibilityHint(titre)
                Button(Textes.Accueil.enPhoto) { espace.photographier(but) }.buttonStyle(BoutonPoche.cerne).accessibilityHint(titre)
            }
            Button(Textes.Factures.ouTrouverLe) { Task { await espace.montrerOu(paiement.jour, fournisseur) } }
                .buttonStyle(BoutonLien(couleur: .white))
                .frame(maxWidth: .infinity)
                .padding(.vertical, -6)
        } else {
            BoutonsPoche(parts: [1, 1, 1.35]) {
                Button(Textes.Accueil.photo) { espace.photographier(but) }.buttonStyle(BoutonPoche.blanc).accessibilityHint(titre)
                Button(Textes.Accueil.fichier) { espace.choisir(.fichiers, pour: but) }.buttonStyle(BoutonPoche.cerne).accessibilityHint(titre)
                if espace.peutDireNon(fournisseur.nature) {
                    Button(Textes.Factures.pasLa) { espace.montrer(.sansPapier(paiement.id)) }.buttonStyle(BoutonPoche.cerne).accessibilityHint(titre)
                } else {
                    // La personne qui dirige le dit dans « Je ne l'ai pas ». Celle qui envoie seulement les papiers le dit ici.
                    Button(Textes.Envoi.enMorceaux(.ticketZ)) { espace.photographier(but, parJour: true) }.buttonStyle(BoutonPoche.cerne).accessibilityHint(titre)
                }
            }
        }
    }
}

// MARK: Les mois d'avant

private struct MoisDAvant: View {
    let papiers: [Papier]
    let aujourdhui: Jour
    let ouvrir: (Papier.ID) -> Void
    @Environment(\.dynamicTypeSize) private var taille

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 11, alignment: .top), count: taille.isAccessibilitySize ? 2 : 3), spacing: 14) {
            ForEach(papiers) { p in
                Button { ouvrir(p.id) } label: { vignette(p) }
                    .buttonStyle(BoutonDoux())
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
            }
        }
    }

    private func vignette(_ p: Papier) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            DessinPapier(p.nature, nom: p.fournisseur, jour: p.jour, montant: p.montant, largeur: 96)
                .padding(.top, 10)
                .frame(maxWidth: .infinity)
                .frame(height: 118, alignment: .top)
                .background(Color(0xE9EEFA))
                .clipShape(.rect(cornerRadius: 9))
                .padding(.bottom, 5)
            Text(Textes.Pochettes.mois(p.jour, aujourdhui: aujourdhui)).texte(15, .semibold, .white)
            Text(p.nature == .releve ? Typo.afficher(p.fournisseur) : Textes.Factures.nom(p.nature)).texte(14, .regular, .white).lineLimit(2)
        }
        .multilineTextAlignment(.leading)
        .contentShape(.rect)
    }
}
