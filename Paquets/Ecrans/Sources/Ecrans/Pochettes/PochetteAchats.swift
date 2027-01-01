import Noyau
import Robot
import SwiftUI

/// Ce qui a été payé et dont la facture manque : combien, chez qui, et de quoi l'envoyer.
struct PochetteAchats: View {
    @Bindable var espace: Espace

    var body: some View {
        // Rangés une seule fois par image : une société peut en avoir des centaines.
        let achats = espace.achats, tous = Espace.ranger(achats, espace.bilan?.gestes ?? [], tenue: espace.ligne)
        ScrollViewReader { lecteur in
            Defile {
                HautAchats(espace: espace, achats: achats, tous: tous)
                feuille(achats, tous)
            }
            .task { retrouver(lecteur) }
            // Touchée tout en bas, une ligne remonte jusqu'à montrer ses boutons.
            .onChange(of: espace.ligne) { montrer(lecteur) }
        }
    }

    private func feuille(_ achats: [Espace.Achat], _ tous: [Espace.Chez]) -> some View {
        // Une liste courte se lit d'un coup d'œil. Une longue se cherche.
        let cherche = espace.toutes ? !achats.isEmpty : tous.count { $0.manquent > 0 } > 12 || !espace.recherche.isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            Filtre(espace: espace, toutes: $espace.toutes, combien: combien(achats, tous))
                // Il reste sous les yeux pendant que la liste défile.
                .visualEffect { vue, place in vue.offset(y: max(0, -place.frame(in: .scrollView).minY)) }
                .zIndex(1)
            if cherche { ChampRecherche(invite: Textes.Factures.chercher, texte: $espace.recherche, fond: .repli).padding(.top, 4) }
            if espace.toutes { parJour(achats) } else { parFournisseur(tous) }
            if !espace.toutes { Aussi(espace: espace).padding(.top, 22) }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Le blanc continue dessous : tirée vers le haut, la liste ne montre pas la pochette.
        .background { UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28).fill(.white).padding(.bottom, -600) }
    }

    /// « 61 fournisseurs », ou « 36 sur 42 » quand il les regarde toutes.
    private func combien(_ achats: [Espace.Achat], _ tous: [Espace.Chez]) -> String {
        if espace.toutes {
            let siens = espace.attendus(achats)
            return Textes.Accueil.sur(siens.count { $0.arrive }, siens.count)
        }
        let n = tous.count { $0.manquent > 0 }
        return n > 0 ? Textes.Pochettes.fournisseurs(n) : ""
    }

    // MARK: À envoyer

    /// Un fournisseur par ligne, le plus gros en haut. En dessous, ce qu'il a déjà demandé.
    @ViewBuilder private func parFournisseur(_ tous: [Espace.Chez]) -> some View {
        let l = espace.lignes(tous)
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(l.aEnvoyer) { ligne($0) }
            if !l.demandees.isEmpty {
                titre(Textes.Pochettes.demandees).padding(.top, l.aEnvoyer.isEmpty ? 0 : 8)
                ForEach(l.demandees) { ligne($0) }
            }
        }
        .padding(.top, 4)
        if l.aEnvoyer.isEmpty, l.demandees.isEmpty {
            if !espace.recherche.isEmpty {
                rien(Textes.Factures.rienTrouve)
            } else if espace.etat == .pret {
                VStack(spacing: 14) {
                    Tete(espace.enPreparation ? .yeux() : .content).frame(width: 110)
                    Text(espace.enPreparation ? Textes.Accueil.envoyerDeja : Textes.Accueil.plusRienIci(espace.prenom)).texte(18, .semibold, .encre).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 30)
            }
        }
    }

    @ViewBuilder private func ligne(_ l: Espace.LigneDAchat) -> some View {
        switch l {
        case .chez(let c): LigneFournisseur(espace: espace, chez: c)
        case .une(let a): LigneAchat(espace: espace, achat: a, titre: .nomEtJour)
        }
    }

    // MARK: Toutes

    /// Jour par jour, janvier d'abord. Ses propres factures au bout.
    @ViewBuilder private func parJour(_ achats: [Espace.Achat]) -> some View {
        let jours = LigneDuJour.ranger(espace.trouves(achats)), ventes = espace.trouves(espace.ventes)
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(jours) { l in
                switch l {
                case .jour(let j): titre(Textes.Pochettes.jour(j, aujourdhui: espace.aujourdhui))
                case .achat(let a): LigneAchat(espace: espace, achat: a)
                }
            }
            if !ventes.isEmpty {
                titre(Textes.Pochettes.vosVentes).padding(.top, 8)
                ForEach(ventes) { LigneAchat(espace: espace, achat: $0) }
            }
        }
        if jours.isEmpty, ventes.isEmpty { rien(achats.isEmpty ? Textes.Factures.videRecuSous : Textes.Factures.rienTrouve) }
    }

    private func titre(_ texte: String) -> some View {
        Text(texte).texte(16, .semibold, .gris)
            .padding(.top, 18)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    private func rien(_ texte: String) -> some View { Text(texte).texte(16, .regular, .gris).padding(.top, 20) }

    // MARK: Retrouver sa ligne

    /// La ligne touchée, ou celle du fournisseur qui la réunit aux autres. `enHaut` : elle est déjà sous les yeux.
    private var ancre: (id: String, enHaut: Bool)? {
        guard let ligne = espace.ligne else { return nil }
        if espace.toutes { return (ligne, espace.achats.prefix(2).contains { $0.id == ligne }) }
        let ids = espace.lignes(espace.parFournisseur).aEnvoyer.map(\.id)
        let id = ids.contains(ligne) ? ligne : espace.fournisseur(de: ligne).map { Espace.LigneDAchat.id(chez: $0.0.clef) } ?? ligne
        return (id, ids.prefix(3).contains(id))
    }

    /// Il revient de l'appareil photo : la ligne qu'il avait touchée est au milieu de l'écran.
    private func retrouver(_ lecteur: ScrollViewProxy) {
        guard let ancre else { return }
        if !ancre.enHaut { lecteur.scrollTo(ancre.id, anchor: .center) }
        montrer(lecteur, ancre.enHaut ? nil : .center)
    }

    /// Sans endroit précis, la liste ne bouge que si la ligne ne se voit pas en entier.
    private func montrer(_ lecteur: ScrollViewProxy, _ ou: UnitPoint? = nil) {
        guard let ancre, !espace.fige else { return }
        Task {
            // La liste n'est pas encore posée quand la pochette, ou la ligne, vient de s'ouvrir.
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(espace.mouvement(.glisse)) { lecteur.scrollTo(ancre.id, anchor: ou) }
        }
    }
}

/// Une ligne de « Toutes » : le nom d'un jour, ou l'un de ses paiements.
private enum LigneDuJour: Identifiable {
    case jour(Jour?)
    case achat(Espace.Achat)

    var id: String {
        switch self {
        case .jour(let j): "jour-" + (j?.complet ?? "")
        case .achat(let a): a.id
        }
    }

    /// Un jour après l'autre, dans l'ordre du calendrier.
    static func ranger(_ achats: [Espace.Achat]) -> [LigneDuJour] {
        var jours: [(jour: Jour?, achats: [Espace.Achat])] = [], rang: [Jour?: Int] = [:]
        for a in achats {
            if let i = rang[a.jour] {
                jours[i].achats.append(a)
            } else {
                rang[a.jour] = jours.count
                jours.append((a.jour, [a]))
            }
        }
        return jours.flatMap { j in [LigneDuJour.jour(j.jour)] + j.achats.map { .achat($0) } }
    }
}

// MARK: Le haut

/// « Il en manque 5 », la somme payée sans facture, et de quoi elle est faite.
private struct HautAchats: View {
    let espace: Espace
    let achats: [Espace.Achat]
    let tous: [Espace.Chez]

    var body: some View {
        let n = espace.manquent(.achats), somme = espace.sansFacture, siens = espace.attendus(achats)
        VStack(alignment: .leading, spacing: 0) {
            Text(titre(n, siens)).gros(n > 0 ? 38 : 25, .white).lineLimit(n > 0 ? 1 : nil)
                // Le nombre est au bout : la phrase se serre autant qu'il faut pour qu'il se voie.
                .minimumScaleFactor(n > 0 ? 0.3 : 0.6)
                .contentTransition(.numericText())
                .accessibilityAddTraits(.isHeader)
            if n > 0, somme > .zero {
                Text(Textes.Accueil.sansFacture(somme)).texte(17, .medium, .white).monospacedDigit().padding(.top, 2)
            }
            // Au-delà, des traits ne se comptent plus : c'est la part de chaque fournisseur qui parle.
            if n > 24 {
                BandeFournisseurs(tous: tous).padding(.top, 14)
                if let gros = Espace.gros(tous) { Text(Textes.Pochettes.gros(gros)).texte(15.5, .medium, .white).padding(.top, 9) }
            } else if !siens.isEmpty {
                Traits(achats: siens).padding(.top, 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 3)
        .padding(.bottom, 18)
    }

    private func titre(_ n: Int, _ siens: [Espace.Achat]) -> String {
        if n > 0 { return Textes.Accueil.ilEnManque(n) }
        if espace.enPreparation { return Textes.Accueil.listeSePrepare }
        guard !siens.isEmpty else { return Textes.Accueil.rienAchete }
        return siens.allSatisfy { $0.arrive } ? Textes.Accueil.toutesArrivees(Jour.moisCommun(siens.compactMap(\.jour))) : Textes.Pochettes.rienDePlus
    }
}

/// Un trait par paiement, du plus ancien au plus récent. Les jaunes manquent, les plus pâles sont demandés.
private struct Traits: View {
    let achats: [Espace.Achat]

    var body: some View {
        Canvas { dessin, taille in
            // Un trait reste un trait, même quand il n'y a que quelques paiements.
            let ecart: CGFloat = achats.count > 60 ? 1 : achats.count > 24 ? 2.5 : 4, n = CGFloat(achats.count)
            let large = min(14, max(0.5, (taille.width - ecart * (n - 1)) / n))
            for (i, a) in achats.enumerated() {
                let haut: CGFloat = a.aEnvoyer ? taille.height : 16
                let trait = CGRect(x: CGFloat(i) * (large + ecart), y: taille.height - haut, width: large, height: haut)
                let teinte: Color = a.aEnvoyer ? .manque : a.manque ? .manque.opacity(0.45) : .white.opacity(a.arrive ? 0.5 : 0.25)
                dessin.fill(Path(roundedRect: trait, cornerRadius: min(3, large / 2)), with: .color(teinte))
            }
        }
        .frame(height: 24)
        .accessibilityElement()
        .accessibilityLabel(Textes.Pochettes.arrivees(achats.count { $0.arrive }, sur: achats.count))
    }
}

/// La part de chaque fournisseur dans ce qui manque, le plus gros à gauche. Au bout, les petits se serrent en fines barres.
private struct BandeFournisseurs: View {
    let tous: [Espace.Chez]

    var body: some View {
        // Un accès qui ne voit pas les sommes : c'est le nombre qui fait la largeur.
        let dus = tous.filter { $0.manquent > 0 }, parSomme = dus.contains { $0.montant > .zero }
        let parts = dus.map { parSomme ? Double($0.montant.centimes) : Double($0.manquent) }.sorted(by: >)
        Canvas { dessin, taille in
            for s in Self.segments(parts, sur: taille.width) {
                dessin.fill(Path(roundedRect: CGRect(x: s.x, y: 0, width: s.large, height: taille.height), cornerRadius: min(4, s.large / 2)), with: .color(.manque))
            }
        }
        .frame(height: 24)
        .accessibilityElement()
        .accessibilityLabel(Textes.Pochettes.fournisseurs(dus.count))
    }

    private nonisolated static func segments(_ parts: [Double], sur largeur: CGFloat) -> [(x: CGFloat, large: CGFloat)] {
        let total = max(1, parts.reduce(0, +)), ecart: CGFloat = 2, fine: CGFloat = 1.5
        var segments: [(x: CGFloat, large: CGFloat)] = [], x: CGFloat = 0
        for (i, part) in parts.enumerated() {
            let large = largeur * CGFloat(part / total) - ecart
            guard large >= 3 else {
                while x + fine <= largeur {
                    segments.append((x, fine))
                    x += fine + ecart
                }
                break
            }
            segments.append((x, i == parts.count - 1 ? largeur - x : large))
            x += large + ecart
        }
        return segments
    }
}

/// « À envoyer », « Toutes », et combien.
private struct Filtre: View {
    let espace: Espace
    @Binding var toutes: Bool
    let combien: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 7) {
                boutons
                Spacer(minLength: 4)
                Text(combien).texte(15, .regular, .gris).monospacedDigit().lineLimit(1).fixedSize()
            }
            HStack(spacing: 7) { boutons }
            VStack(alignment: .leading, spacing: 7) { boutons }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background { UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28).fill(.white).padding(.horizontal, -18) }
        .sensoryFeedback(.selection, trigger: toutes)
    }

    @ViewBuilder private var boutons: some View {
        bouton(Textes.Accueil.aEnvoyer, la: !toutes) { choisir(false) }
        bouton(Textes.Accueil.toutes, la: toutes) { choisir(true) }
    }

    private func bouton(_ nom: String, la: Bool, _ toucher: @escaping () -> Void) -> some View {
        Button(action: toucher) {
            Text(nom).texte(16, .semibold, la ? .white : .encre).lineLimit(1).fixedSize()
                .padding(.horizontal, 15)
                .frame(minHeight: 44)
                .background(la ? Color.encre : Color(0xE9ECF5), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(BoutonDoux())
        .accessibilityAddTraits(la ? .isSelected : [])
    }

    private func choisir(_ tout: Bool) {
        withAnimation(espace.mouvement(.bref)) {
            toutes = tout
            if !tout { espace.recherche = "" }
        }
    }
}

// MARK: L'année, et ce qui vient sans lui

private struct Aussi: View {
    let espace: Espace

    var body: some View {
        let bilan: BilanEnCours? = espace.voitTout ? espace.bilan.flatMap { $0.aFaire.isEmpty ? nil : $0 } : nil
        let seuls: MoisEnCours? = espace.mois.flatMap { $0.sources.isEmpty && $0.propositions.isEmpty ? nil : $0 }
        if bilan != nil || seuls != nil {
            VStack(spacing: 0) {
                if let b = bilan { LigneGenre(genre: .societe, nom: Textes.Bilan.titre(b.annee), sous: Textes.Bilan.sous(b)) { espace.ouvrir(.annee) } }
                if bilan != nil, seuls != nil { TraitDecale() }
                if let m = seuls { LigneGenre(genre: .deja, nom: Textes.Factures.sansVous, sous: Textes.papiers(m.sansVous)) { espace.ouvrir(.sansVous) } }
            }
            .background(Color.repli)
            .clipShape(.rect(cornerRadius: 22))
            .padding(.horizontal, -4)
        }
    }
}
