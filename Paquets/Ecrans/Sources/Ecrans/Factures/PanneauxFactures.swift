import Noyau
import SwiftUI

/// « Je ne l'ai pas » : le client dit pourquoi, et chaque réponse a sa suite.
struct PanneauSansPapier: View {
    let espace: Espace
    let paiement: Paiement.ID

    var body: some View {
        if let (f, p) = espace.fournisseur(de: paiement), let mois = espace.mois, let premier = Motif.proposes(pour: f.nature).first {
            let motifs = Motif.proposes(pour: f.nature), motif = espace.motif ?? premier
            PanneauBas(fermer: { espace.montrer(nil) }, choix: AnyHashable(motif)) {
                TitrePanneau(Textes.SansPapier.titre(f, p, mois: mois.mois)).padding(.bottom, 6)
                ForEach(motifs, id: \.self) { m in
                    Rond(texte: Textes.SansPapier.nom(m, f.nature), coche: m == motif) {
                        withAnimation(espace.mouvement(.bref)) { espace.motif = m }
                    }
                }
                suite(motif, f.nature, p).padding(.top, 8)
            } boutons: {
                Button(Textes.SansPapier.bouton(motif, f.nature, collaborateur: espace.collaborateur)) {
                    Task { await espace.expliquer(paiement, motif) }
                }
                .buttonStyle(BoutonPrincipal())
                .disabled(espace.cherche)
            }
            .sensoryFeedback(.selection, trigger: motif)
        }
    }

    @ViewBuilder private func suite(_ m: Motif, _ nature: Nature, _ p: Paiement) -> some View {
        let texte = Textes.SansPapier.suite(m, nature, collaborateur: espace.collaborateur)
        // Un document qui manque ne coûte pas de TVA : il n'y a rien à craindre à le dire.
        if nature == .document || !m.passeOutre {
            Text(texte).texte(15, .regular, .encreDouce).lineSpacing(2)
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
                .background(Color.fond, in: .rect(cornerRadius: 14))
        } else if m == .sansFacture {
            Avertissement(alertes: PasserOutre.sansFacture(p.montant, collaborateur: espace.collaborateur))
        } else {
            Avertissement(alertes: [PasserOutre.sansTicketZ(texte)])
        }
    }
}

/// Toutes les autres façons d'envoyer un papier. Tout arrive au même endroit.
struct PanneauAutrement: View {
    let espace: Espace
    let but: Prise.But

    var body: some View {
        PanneauBas(fermer: { espace.montrer(nil) }) {
            ligne(.mesPhotos, Textes.Envoi.mesPhotos, Textes.Envoi.mesPhotosSous) { espace.choisir(.photos, pour: but) }
            Trait()
            ligne(.fichier, Textes.Envoi.unFichier, Textes.Envoi.unFichierSous) { espace.choisir(.fichiers, pour: but) }
            if let adresse = espace.societe?.adressePapiers, !adresse.isEmpty {
                Trait()
                ligne(.mail, Textes.Envoi.unMail, Textes.Envoi.unMailSous(adresse)) { espace.copierAdresse() }
            }
        } boutons: {}
    }

    private func ligne(_ i: Icone, _ nom: String, _ sous: String, _ faire: @escaping () -> Void) -> some View {
        Button(action: faire) {
            HStack(spacing: 14) {
                Pastille(icone: i.rawValue)
                NomEtSous(nom: nom, sous: sous)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 10)
            .frame(minHeight: 68)
        }
        .buttonStyle(BoutonLigne())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Quand rappeler ce qui manque : une seule fois par semaine, ou jamais.
struct PanneauRappel: View {
    let espace: Espace
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var ouvrir
    @State private var choisi: Rappel?

    var body: some View {
        // Il les a refusés un jour : l'iPhone ne posera plus la question, seuls ses réglages peuvent les rouvrir.
        let rappel = choisi ?? espace.rappel, bloque = espace.permis == false && rappel != .jamais
        PanneauBas(fermer: { espace.montrer(nil) }, choix: AnyHashable(rappel)) {
            TitrePanneau(Textes.Rappels.titre).padding(.bottom, 6)
            ForEach(Rappel.allCases, id: \.self) { r in
                Rond(texte: Textes.Rappels.nom(r), coche: r == rappel) { withAnimation(espace.mouvement(.bref)) { choisi = r } }
            }
            Text(bloque ? Textes.Rappels.bloques : Textes.Rappels.detail(rappel)).texte(15, .regular, .encreDouce).lineSpacing(2)
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
                .background(Color.fond, in: .rect(cornerRadius: 14))
                .padding(.top, 8)
        } boutons: {
            Button(bloque ? Textes.Rappels.reglages : Textes.Rappels.valider) {
                espace.garderRappel(rappel)
                if bloque, let page = URL(string: UIApplication.openNotificationSettingsURLString) { ouvrir(page) }
            }
            .buttonStyle(BoutonPrincipal())
        }
        .sensoryFeedback(.selection, trigger: rappel)
        .task(id: phase) { await espace.lirePermis() }
    }
}
