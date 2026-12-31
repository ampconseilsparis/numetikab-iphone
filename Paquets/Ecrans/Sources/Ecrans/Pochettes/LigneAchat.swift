import Noyau
import SwiftUI

/// Un paiement et sa case. Touché, il s'ouvre sur place : de quoi envoyer sa facture, ou dire qu'on ne l'a pas.
struct LigneAchat: View {
    /// Ce qui l'annonce : son fournisseur, avec ou sans le jour ; ou le jour seul, sous le nom de son mois.
    enum Titre: Hashable { case nom, nomEtJour, jour }

    let espace: Espace
    let achat: Espace.Achat
    var titre = Titre.nom
    @Environment(\.dynamicTypeSize) private var taille

    /// Ouverte : de quoi envoyer sa facture, ou changer sa réponse.
    private var ouverte: Bool { espace.ligne == achat.id && seDeplie }
    private var seDeplie: Bool { achat.manque || achat.dit != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                ligne.clipShape(.rect(cornerRadius: 18))
                CaseAchat(espace: espace, achat: achat) { photographier() }
            }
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
        if seDeplie {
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
            if titre != .jour { Initiale(nom: achat.nom) }
            DeuxBouts {
                VStack(alignment: .leading, spacing: 1) {
                    if titre == .jour {
                        Text(achat.jour.map(Textes.Pochettes.jourDuMois) ?? achat.nom).texte(16.5, .semibold, .encre)
                    } else if taille.isAccessibilitySize {
                        Text(Typo.afficher(achat.nom)).texte(17, .semibold, .encre)
                    } else {
                        NomQuiTient(achat.nom, 17, .semibold, lignes: taille < .xxLarge ? 2 : 3)
                    }
                    if !sous.isEmpty { DetailQuiTient(long: sous, court: court) }
                }
                .multilineTextAlignment(.leading)
            } droite: {
                if let m = achat.montant { Text(m.complet).texte(17, .semibold, .encre).monospacedDigit().lineLimit(1).fixedSize() }
            }
        }
        .padding(.vertical, titre == .jour ? 5 : 8)
        // Dedans, et pas autour : l'arrondi de la ligne mordait sur la première lettre.
        .padding(.leading, 8)
        .padding(.trailing, 4)
        .frame(minHeight: titre == .jour ? 56 : 66)
    }

    /// « par carte », ou ce qu'il en a dit, ou où elle en est.
    private var sous: String {
        if achat.dit != nil || (!achat.manque && achat.papier == nil), let suite = espace.suite(achat.etat, achat.nature, de: achat.id) { return suite }
        if achat.manque, achat.demande { return Textes.Pochettes.demandee(achat.nature) }
        if achat.manque, titre == .nomEtJour { return Textes.Pochettes.quand(achat.jour, achat.moyen) }
        return achat.moyen.map { Typo.afficher($0) } ?? espace.suite(achat.etat, achat.nature, de: achat.id) ?? ""
    }

    /// Son jour suffit, quand la ligne est trop étroite pour dire aussi comment elle a été payée.
    private var court: String? { achat.aEnvoyer && titre == .nomEtJour ? achat.jour.map { Textes.Pochettes.quand($0, nil) } : nil }

    private func deplier() { withAnimation(espace.mouvement(.glisse)) { espace.ligne = espace.ligne == achat.id ? nil : achat.id } }

    /// Sa ligne reste notée : il la retrouve en revenant.
    private func photographier() {
        espace.ligne = achat.id
        espace.photographier(.papier(achat.id))
    }
}

/// La première lettre d'un fournisseur, dans son rond.
struct Initiale: View {
    let nom: String

    var body: some View {
        Text(Textes.initiale(nom)).font(.system(size: 17, weight: .bold)).foregroundStyle(Color.encreDouce)
            .frame(width: 42, height: 42)
            .background(Color(0xE4E9F4), in: .circle)
            .accessibilityHidden(true)
    }
}

// MARK: La case

/// La forme d'une case, la même partout : elle attend un papier.
enum FormeDeCase {
    static let taille = CGSize(width: 32, height: 42)
    /// La place du doigt.
    static let place = CGSize(width: 46, height: 52)
    static let gris = Color(0xC9CFDD)
    static var bord: RoundedRectangle { RoundedRectangle(cornerRadius: 7) }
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
        let place = FormeDeCase.place
        // Même déjà demandée, il peut l'avoir retrouvée.
        if achat.manque {
            Button(action: montrer) {
                forme.frame(width: place.width).frame(minHeight: place.height).contentShape(.rect)
            }
            .buttonStyle(BoutonDoux())
            .accessibilityLabel(Textes.Pochettes.montrer(achat.nature, achat.nom))
        } else {
            let enLAir = neuve && !posee
            forme.frame(width: place.width).frame(minHeight: place.height)
                .scaleEffect(enLAir ? 1.9 : 1)
                .rotationEffect(.degrees(enLAir ? -16 : 0))
                .onAppear { withAnimation(espace.mouvement(.spring(duration: 0.5, bounce: 0.35).delay(0.25))) { posee = true } }
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var forme: some View {
        let bord = FormeDeCase.bord, gris = FormeDeCase.gris
        ZStack {
            if achat.manque {
                if achat.demande { bord.strokeBorder(gris, lineWidth: 2) } else { bord.fill(Color.manque) }
                Image(systemName: Icone.camera.rawValue).font(.system(size: 15, weight: .semibold)).foregroundStyle(achat.demande ? Color.gris : .encre)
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
        .frame(width: FormeDeCase.taille.width, height: FormeDeCase.taille.height)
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

// MARK: Ouverte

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

// MARK: Un fournisseur

/// Tout ce qui manque chez un fournisseur, sur une ligne. Touchée, elle ouvre sa page.
struct LigneFournisseur: View {
    let espace: Espace
    let chez: Espace.Chez
    @Environment(\.dynamicTypeSize) private var taille

    var body: some View {
        Button { espace.ouvrir(page) } label: { contenu }
            .buttonStyle(BoutonLigne())
            .clipShape(.rect(cornerRadius: 18))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            // Comme les autres lignes : le doigt appuie un peu plus large que le texte.
            .padding(.horizontal, -8)
    }

    /// Un geste dont le cabinet ne donne que le nombre garde sa page à lui.
    private var page: Page { chez.achats.isEmpty ? chez.geste.map { .geste($0.id) } ?? .fournisseur(chez.id) : .fournisseur(chez.id) }

    private var contenu: some View {
        HStack(spacing: 0) {
            HStack(spacing: 11) {
                Initiale(nom: chez.nom)
                DeuxBouts {
                    VStack(alignment: .leading, spacing: 1) {
                        if taille.isAccessibilitySize { Text(Typo.afficher(chez.nom)).texte(17, .semibold, .encre) } else { NomQuiTient(chez.nom, 17, .semibold, lignes: taille < .xxLarge ? 2 : 3) }
                        DetailQuiTient(long: espace.resume(chez), court: chez.manquent > 0 && chez.demandees == 0 ? espace.combien(chez) : nil)
                    }
                    .multilineTextAlignment(.leading)
                } droite: {
                    if chez.montant > .zero { Text(chez.montant.rond).texte(17, .semibold, .encre).monospacedDigit().lineLimit(1).fixedSize() }
                }
            }
            .padding(.vertical, 8)
            .padding(.trailing, 4)
            pile.frame(width: FormeDeCase.place.width).frame(minHeight: FormeDeCase.place.height)
        }
        .padding(.leading, 8)
        .frame(minHeight: 66)
    }

    /// Une pile de cases, et combien il en manque.
    @ViewBuilder private var pile: some View {
        let bord = FormeDeCase.bord, taille = FormeDeCase.taille
        ZStack {
            if chez.manquent > 0 {
                bord.fill(Color.manque.opacity(0.42)).rotationEffect(.degrees(9)).offset(x: 1.5, y: -0.5)
                bord.fill(Color.manque)
                Text(String(chez.manquent)).font(.system(size: chez.manquent > 99 ? 13 : 16, weight: .bold)).monospacedDigit().foregroundStyle(Color.encre)
            } else {
                bord.strokeBorder(FormeDeCase.gris, lineWidth: 2)
                Image(systemName: Icone.attente.rawValue).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.gris)
            }
        }
        .frame(width: taille.width, height: taille.height)
        // Le nombre est déjà dit en toutes lettres.
        .accessibilityHidden(true)
    }
}

extension Color {
    /// Un repli sur la feuille blanche.
    static let repli = Color(0xF2F4F9)
}
