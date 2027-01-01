import Noyau
import SwiftUI

// Le papier vient d'être pris : ce qui a été lu s'allume, il file dans sa pochette, et la pastille le dit.

/// Le papier au milieu de l'écran, puis son vol jusqu'à sa pochette.
struct Vol: View {
    let espace: Espace
    let envol: Envol
    let m: Mesures
    /// Il y est.
    let arrive: (Pochette) -> Void
    /// Le nom, la date, le total : combien sont allumés.
    @State private var zones = 0
    @State private var parti = false
    @Environment(\.accessibilityReduceMotion) private var calme

    var body: some View {
        let tuile = m.tuile(envol.ou), c = m.cadre
        ZStack(alignment: .topLeading) {
            // Il monte un peu moins vite qu'il ne glisse : son chemin s'arrondit.
            ImagePapier(cliche: envol.cliche, place: c.size, zones: zones)
                .scaleEffect(parti ? min(0.4, (tuile.width - 12) / c.width) : 1)
                .opacity(parti ? 0.9 : 1)
                .offset(x: parti ? tuile.midX - c.midX : 0)
                .animation(.timingCurve(0.3, 0, 0.5, 1, duration: 0.54), value: parti)
                .offset(y: parti ? tuile.minY - c.midY : 0)
                .animation(.timingCurve(0.6, -0.12, 0.8, 0.7, duration: 0.54), value: parti)
                .offset(x: c.minX, y: c.minY)
            etiquette
                .frame(width: m.ecran.width)
                .offset(y: m.haut + 60)
                .opacity(zones > 0 && !parti ? 1 : 0)
                .animation(.bref, value: zones)
                .animation(.bref, value: parti)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task { await jouer() }
    }

    private var etiquette: some View {
        let l = envol.cliche.lecture
        return HStack(spacing: 10) {
            Circle().fill(envol.ou.fond).frame(width: 30, height: 30)
                .overlay { Image(systemName: Icone.coche.rawValue).font(.system(size: 14, weight: .heavy)).foregroundStyle(envol.ou.encre) }
            Text(Typo.afficher(l.fournisseur ?? Textes.Factures.nom(l.nature))).texte(16, .bold, .encre)
            if let montant = l.montant { Text(montant.complet).texte(16, .medium, .encre).monospacedDigit() }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .dynamicTypeSize(...(.xLarge))
        .padding(.leading, 7)
        .padding(.trailing, 17)
        .frame(minHeight: 44)
        .background(.white.opacity(0.95), in: .capsule)
        .shadow(color: .black.opacity(0.3), radius: 9, y: 5)
        .padding(.horizontal, 20)
    }

    private func jouer() async {
        for i in 1...3 {
            withAnimation(calme ? nil : Animation.bref) { zones = i }
            try? await Task.sleep(for: .milliseconds(130))
        }
        try? await Task.sleep(for: .milliseconds(calme ? 500 : 250))
        if !calme, !Task.isCancelled {
            parti = true
            try? await Task.sleep(for: .milliseconds(540))
        }
        // Un autre papier part déjà : c'est lui qui se montre.
        guard !Task.isCancelled, espace.envol?.id == envol.id else { return }
        withAnimation(espace.mouvement(.glisse)) { espace.envol = nil }
        arrive(envol.ou)
    }
}

/// « Rangée dans Achats », et pendant quelques secondes « Annuler ». Au-dessus du quai, sur tous les écrans.
struct PastilleDepart: View {
    let espace: Espace
    let m: Mesures

    var body: some View {
        ZStack(alignment: .bottom) {
            if espace.prise.etape == .lit, espace.vue != .photo {
                enLecture.transition(.opacity.combined(with: .offset(y: 8)))
            } else if espace.envol == nil || espace.fige, let p = espace.partance {
                rangee(p).id(p.id).transition(.opacity.combined(with: .offset(y: 8)))
            }
        }
        .lineLimit(2)
        .minimumScaleFactor(0.75)
        .dynamicTypeSize(...(.xxLarge))
        .frame(width: m.ecran.width - 24, height: max(0, pied), alignment: .bottom)
        .offset(x: 12)
    }

    /// Au-dessus de la petite carte, ou juste au-dessus du quai quand une pochette est ouverte.
    private var pied: CGFloat {
        if espace.pochette == nil { return m.petite.minY - (espace.moisFini ? 44 : 16) }
        return m.clavier > 0 ? m.ecran.height - m.clavier - 70 : m.quai - 14
    }

    private var enLecture: some View {
        HStack(spacing: 11) {
            ProgressView().tint(Color.mentheVive)
            Text(Textes.Accueil.jeLesLis(max(1, espace.prise.vus))).texte(16, .semibold, .white)
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 58)
        .background(Color(0x180F08).opacity(0.92), in: .rect(cornerRadius: 29))
        .accessibilityElement(children: .combine)
    }

    private func rangee(_ p: Partance) -> some View {
        let nature = p.lecture?.nature ?? .facture, retour = espace.rattrapable
        let titre = p.deja ? Textes.Accueil.deja(nature) : Textes.Accueil.rangee(nature, dans: p.ou.nom, plusieurs: p.cliches.count), sous = self.sous(p, nature)
        return HStack(spacing: 9) {
            Image(systemName: Icone.coche.rawValue).font(.system(size: 17, weight: .heavy)).foregroundStyle(Color.mentheVive).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(titre).texte(16, .semibold, .white)
                if let sous { Text(sous).texte(15, .medium, .white) }
            }
            .padding(.vertical, 7)
            .accessibilityElement(children: .combine)
            if retour, manqueUnePage(p, nature) {
                Button(Textes.Accueil.page(p.photos.count + 1, sur: nil)) { espace.ajouterPage() }.buttonStyle(BoutonDePastille())
            }
            if retour { Button(Textes.annuler) { espace.annulerDepart() }.buttonStyle(BoutonDePastille()) }
            if p.renvoyable { Button(Textes.Accueil.renvoyer) { Task { await espace.renvoyer() } }.buttonStyle(BoutonDePastille()) }
        }
        .padding(.leading, 17)
        .padding(.trailing, retour || p.renvoyable ? 6 : 20)
        .frame(minHeight: 58)
        .background(Color(0x180F08).opacity(0.92), in: .rect(cornerRadius: 29))
        .shadow(color: .black.opacity(0.3), radius: 10, y: 5)
        .onAppear { AccessibilityNotification.Announcement([titre, sous].compactMap { $0 }.joined(separator: ". ")).post() }
    }

    private func sous(_ p: Partance, _ nature: Nature) -> String? {
        if p.deja { return nil }
        if !espace.reseau { return Textes.Accueil.garde(nature) }
        if p.inconnu { return Textes.Accueil.pasDansLaListe(nature) }
        guard p.ou == .achats, nature != .ticketCarte else { return nil }
        let tva = p.cliches.compactMap(\.lecture.tva).reduce(.zero, +)
        return tva > .zero ? Textes.Accueil.tva(tva) : nil
    }

    /// Rien ne dit qu'il est entier : il peut avoir une deuxième page.
    private func manqueUnePage(_ p: Partance, _ nature: Nature) -> Bool {
        guard !p.photos.isEmpty, p.cliches.count == 1, let l = p.lecture, ![.ticketZ, .courrier, .ticketCarte].contains(nature) else { return false }
        return l.montant == nil || l.tva == nil
    }
}

private struct BoutonDePastille: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .texte(16, .semibold, .white)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minHeight: 46)
            .background(.white.opacity(0.2), in: .capsule)
            .fixedSize()
            .contentShape(.capsule)
            .enfonce(configuration.isPressed)
    }
}
