import Noyau
import Robot
import SwiftUI

/// Ce qui a été payé, et sa facture : combien il en manque, puis un paiement par ligne avec sa case.
struct PochetteAchats: View {
    @Bindable var espace: Espace

    var body: some View {
        ScrollViewReader { lecteur in
            Defile {
                HautAchats(espace: espace, achats: espace.achatsDuMois)
                feuille
            }
            .task { retrouver(lecteur) }
            // Touchée tout en bas, une ligne remonte jusqu'à montrer ses boutons.
            .onChange(of: espace.ligne) { montrer(lecteur) }
        }
    }

    private var feuille: some View {
        VStack(alignment: .leading, spacing: 0) {
            Filtre(espace: espace, toutes: $espace.toutes)
                // Il reste sous les yeux pendant que la liste défile.
                .visualEffect { vue, place in vue.offset(y: max(0, -place.frame(in: .scrollView).minY)) }
                .zIndex(1)
            if espace.toutes, !espace.achats.isEmpty { ChampRecherche(invite: Textes.Factures.chercher, texte: $espace.recherche, fond: .repli).padding(.top, 4) }
            liste
            if !espace.toutes { Aussi(espace: espace).padding(.top, 22) }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Le blanc continue dessous : tirée vers le haut, la liste ne montre pas la pochette.
        .background { UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28).fill(.white).padding(.bottom, -600) }
    }

    // MARK: La liste

    /// À envoyer : celles qui manquent, et la ligne touchée même si son papier vient d'arriver.
    private var montres: [Espace.Achat] {
        espace.toutes ? espace.trouves(espace.achats) : espace.achats.filter { $0.aEnvoyer || $0.id == espace.ligne }
    }

    @ViewBuilder private var liste: some View {
        let jours = JourAchats.ranger(montres)
        let ventes = espace.toutes ? espace.trouves(espace.ventes) : []
        if jours.isEmpty, ventes.isEmpty { vide }
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(jours) { j in
                Text(Textes.Pochettes.jour(j.jour, aujourdhui: espace.aujourdhui)).texte(16, .semibold, .gris)
                    .padding(.top, 18)
                    .padding(.bottom, 2)
                    .accessibilityAddTraits(.isHeader)
                ForEach(j.achats) { a in LigneAchat(espace: espace, achat: a).id(a.id) }
            }
            if !ventes.isEmpty {
                Text(Textes.Pochettes.vosVentes).texte(16, .semibold, .gris)
                    .padding(.top, 26)
                    .padding(.bottom, 2)
                    .accessibilityAddTraits(.isHeader)
                ForEach(ventes) { a in LigneAchat(espace: espace, achat: a).id(a.id) }
            }
        }
    }

    @ViewBuilder private var vide: some View {
        if espace.toutes {
            Text(espace.achats.isEmpty ? Textes.Factures.videRecuSous : Textes.Factures.rienTrouve).texte(16, .regular, .gris).padding(.top, 20)
        } else if espace.etat == .pret {
            VStack(spacing: 14) {
                Tete(.content).frame(width: 110)
                Text(Textes.Accueil.plusRienIci(espace.prenom)).texte(18, .semibold, .encre).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 34)
        }
    }

    /// Il revient de l'appareil photo : la ligne qu'il avait touchée est au milieu de l'écran. Les deux premières y sont déjà.
    private func retrouver(_ lecteur: ScrollViewProxy) {
        guard let ligne = espace.ligne else { return }
        let ou: UnitPoint? = montres.suffix(2).contains { $0.id == ligne } ? nil : .center
        lecteur.scrollTo(ligne, anchor: ou)
        montrer(lecteur, ou)
    }

    /// Sans endroit précis, la liste ne bouge que si la ligne ne se voit pas en entier.
    private func montrer(_ lecteur: ScrollViewProxy, _ ou: UnitPoint? = nil) {
        guard let ligne = espace.ligne, !espace.fige else { return }
        Task {
            // La liste n'est pas encore posée quand la pochette, ou la ligne, vient de s'ouvrir.
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(espace.mouvement(.glisse)) { lecteur.scrollTo(ligne, anchor: ou) }
        }
    }
}

/// Les paiements d'un même jour.
private struct JourAchats: Identifiable {
    let jour: Jour?
    var achats: [Espace.Achat]
    var id: String { jour?.complet ?? "" }

    /// Le plus récent en haut.
    static func ranger(_ achats: [Espace.Achat]) -> [JourAchats] {
        var jours: [JourAchats] = []
        for a in achats.reversed() {
            if let i = jours.firstIndex(where: { $0.jour == a.jour }) { jours[i].achats.append(a) } else { jours.append(JourAchats(jour: a.jour, achats: [a])) }
        }
        return jours
    }
}

// MARK: Le haut

/// « Il en manque 5 », la somme payée sans facture, et un trait par paiement.
private struct HautAchats: View {
    let espace: Espace
    let achats: [Espace.Achat]

    var body: some View {
        let n = achats.count { $0.aEnvoyer }, somme = espace.sansFacture
        VStack(alignment: .leading, spacing: 0) {
            Text(titre(n)).gros(n > 0 ? 38 : 25, .white).lineLimit(n > 0 ? 1 : nil).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .accessibilityAddTraits(.isHeader)
            if n > 0, somme > .zero {
                Text(Textes.Accueil.sansFacture(somme)).texte(17, .medium, .white).monospacedDigit().padding(.top, 2)
            }
            if !achats.isEmpty { Traits(achats: achats).padding(.top, 14) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 3)
        .padding(.bottom, 18)
    }

    private func titre(_ n: Int) -> String {
        if n > 0 { return Textes.Accueil.ilEnManque(n) }
        guard !achats.isEmpty else { return Textes.Accueil.rienAchete }
        return achats.allSatisfy { $0.arrive } ? Textes.Accueil.toutesArrivees(Jour.moisCommun(achats.compactMap(\.jour))) : Textes.Pochettes.rienDePlus
    }
}

/// Un trait par paiement, du plus ancien au plus récent. Les jaunes manquent.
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
                dessin.fill(Path(roundedRect: trait, cornerRadius: min(3, large / 2)), with: .color(a.aEnvoyer ? .manque : .white.opacity(a.arrive ? 0.5 : 0.25)))
            }
        }
        .frame(height: 24)
        .accessibilityElement()
        .accessibilityLabel(Textes.Pochettes.arrivees(achats.count { $0.arrive }, sur: achats.count))
    }
}

/// « À envoyer », « Toutes », et combien sont arrivées.
private struct Filtre: View {
    let espace: Espace
    @Binding var toutes: Bool

    var body: some View {
        let achats = espace.achatsDuMois, combien = Textes.Accueil.sur(achats.count { $0.arrive }, achats.count)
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
        withAnimation(espace.mouvement(.bref)) { toutes = tout }
        if !tout { espace.recherche = "" }
    }
}

// MARK: Un paiement

private struct LigneAchat: View {
    let espace: Espace
    let achat: Espace.Achat
    @Environment(\.dynamicTypeSize) private var taille

    /// Ouverte : de quoi envoyer sa facture, ou changer sa réponse.
    private var ouverte: Bool { espace.ligne == achat.id && (achat.aEnvoyer || achat.dit != nil) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                ligne.clipShape(.rect(cornerRadius: 18))
                CaseAchat(espace: espace, achat: achat) { photographier() }
            }
            .padding(.leading, 8)
            if ouverte {
                Depliee(espace: espace, achat: achat)
                    .padding(.horizontal, 12)
                    .padding(.top, 4)
                    .padding(.bottom, 14)
                    .transition(.opacity)
            }
        }
        .background(ouverte ? Color.repli : .clear, in: .rect(cornerRadius: 22))
        .padding(.horizontal, -8)
    }

    @ViewBuilder private var ligne: some View {
        if achat.aEnvoyer || achat.dit != nil {
            Button { deplier() } label: { contenu }
                .buttonStyle(BoutonLigne())
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(ouverte ? [.isButton, .isSelected] : .isButton)
                .accessibilityValue(achat.aEnvoyer ? Textes.Pochettes.manque(achat.nature) : "")
        } else if let papier = achat.papier {
            Button { espace.eclairer(.papier(papier.id)) } label: { contenu }
                .buttonStyle(BoutonLigne())
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(Textes.Accueil.voirPapier)
        } else {
            contenu.accessibilityElement(children: .combine)
        }
    }

    private var contenu: some View {
        HStack(spacing: 11) {
            Text(Textes.initiale(achat.nom)).font(.system(size: 17, weight: .bold)).foregroundStyle(Color.encreDouce)
                .frame(width: 42, height: 42)
                .background(Color(0xE4E9F4), in: .circle)
                .accessibilityHidden(true)
            DeuxBouts {
                VStack(alignment: .leading, spacing: 1) {
                    if taille.isAccessibilitySize { Text(Typo.afficher(achat.nom)).texte(17, .semibold, .encre) } else { NomQuiTient(achat.nom, 17, .semibold) }
                    if !sous.isEmpty { Text(sous).texte(15, .regular, .gris) }
                }
                .multilineTextAlignment(.leading)
            } droite: {
                if let m = achat.montant { Text(m.complet).texte(17, .semibold, .encre).monospacedDigit().lineLimit(1).fixedSize() }
            }
        }
        .padding(.vertical, 8)
        .padding(.trailing, 4)
        .frame(minHeight: 66)
    }

    /// « par carte », ou ce qu'il en a dit, ou où elle en est.
    private var sous: String {
        if achat.dit != nil || achat.papier == nil, let suite = espace.suite(achat.etat, achat.nature, de: achat.id) { return suite }
        return achat.moyen.map { Typo.afficher($0) } ?? espace.suite(achat.etat, achat.nature, de: achat.id) ?? ""
    }

    private func deplier() { withAnimation(espace.mouvement(.glisse)) { espace.ligne = espace.ligne == achat.id ? nil : achat.id } }

    /// Sa ligne reste notée : il la retrouve en revenant.
    private func photographier() {
        espace.ligne = achat.id
        espace.photographier(.papier(achat.id))
    }
}

/// La case d'un paiement : jaune quand la facture manque, une feuille quand elle est là, barrée quand il ne l'a pas.
private struct CaseAchat: View {
    let espace: Espace
    let achat: Espace.Achat
    let montrer: () -> Void
    @State private var posee = false
    @Environment(\.accessibilityReduceMotion) private var calme

    /// Elle vient d'arriver sous ses yeux : elle se pose comme un tampon.
    private var neuve: Bool { achat.arrive && espace.ligne == achat.id && !calme && !espace.fige }

    var body: some View {
        if achat.aEnvoyer {
            Button(action: montrer) {
                forme.frame(width: 46).frame(minHeight: 52).contentShape(.rect)
            }
            .buttonStyle(BoutonDoux())
            .accessibilityLabel(Textes.Pochettes.montrer(achat.nature, achat.nom))
        } else {
            let enLAir = neuve && !posee
            forme.frame(width: 46).frame(minHeight: 52)
                .scaleEffect(enLAir ? 1.9 : 1)
                .rotationEffect(.degrees(enLAir ? -16 : 0))
                .onAppear { withAnimation(espace.mouvement(.spring(duration: 0.5, bounce: 0.35).delay(0.25))) { posee = true } }
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var forme: some View {
        let bord = RoundedRectangle(cornerRadius: 7), gris = Color(0xC9CFDD)
        ZStack {
            if achat.aEnvoyer {
                bord.fill(Color.manque)
                Image(systemName: Icone.camera.rawValue).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.encre)
            } else if achat.dit != nil {
                bord.strokeBorder(gris, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                Barre().stroke(gris, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            } else {
                bord.strokeBorder(gris, lineWidth: 2)
                VStack(alignment: .leading, spacing: 4.5) {
                    ForEach([16, 15, 10] as [CGFloat], id: \.self) { l in Capsule().fill(gris).frame(width: l, height: 2.5) }
                }
            }
        }
        .frame(width: 32, height: 42)
    }
}

/// D'un coin à l'autre : il n'y aura pas de facture.
private nonisolated struct Barre: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 7, y: r.maxY - 9))
        p.addLine(to: CGPoint(x: r.maxX - 7, y: r.minY + 9))
        return p
    }
}

/// La ligne ouverte : ce que dit le cabinet, où trouver la facture, et les façons de l'envoyer.
private struct Depliee: View {
    let espace: Espace
    let achat: Espace.Achat

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            if let motif = achat.dit {
                Text(Textes.SansPapier.etat(motif, achat.nature, collaborateur: espace.collaborateur)).texte(16, .regular, .encreDouce)
                if espace.voitTout { Button(Textes.changer) { espace.changer(achat.id) }.buttonStyle(BoutonPoche.clair) }
            } else {
                if let mot = achat.mot { note(Textes.Factures.ecrit(espace.collaborateur), mot) }
                if !achat.ou.isEmpty { note(achat.nature.estFeminin ? Textes.Factures.ouTrouver : Textes.Factures.ouTrouverLe, achat.ou) }
                boutons
            }
        }
    }

    private func note(_ titre: String, _ corps: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titre).texte(15.5, .semibold, .encre)
            Text(Typo.afficher(corps)).texte(15.5, .regular, .encreDouce).lineSpacing(2)
        }
        .accessibilityElement(children: .combine)
    }

    private var boutons: some View {
        let but = Prise.But.papier(achat.id)
        return BoutonsPoche(parts: [1, 1, 1.35]) {
            Button(Textes.Accueil.photo) { espace.photographier(but) }.buttonStyle(BoutonPoche.fonce)
            Button(Textes.Accueil.fichier) { espace.choisir(.fichiers, pour: but) }.buttonStyle(BoutonPoche.clair)
            if espace.peutDireNon(achat.nature) {
                Button(Textes.Factures.pasLa) { espace.montrer(.sansPapier(achat.id)) }.buttonStyle(BoutonPoche.clair)
            }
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

private extension Espace.Achat {
    /// Ce qu'il en a dit, s'il ne l'a pas.
    var dit: Motif? { if case .explique(let m)? = etat { m } else { nil } }
    /// Elle est là, ou en route.
    var arrive: Bool { !aEnvoyer && dit == nil }
}

private extension Color {
    /// Un repli sur la feuille blanche.
    static let repli = Color(0xF2F4F9)
}
