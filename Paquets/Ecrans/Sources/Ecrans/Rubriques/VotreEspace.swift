import Noyau
import SwiftUI

/// Ce qui regarde la personne : ses sociétés, son rappel, son téléphone, son accès.
struct PanneauEspace: View {
    let espace: Espace
    @Environment(\.openURL) private var ouvrir

    var body: some View {
        PanneauBas(fermer: { espace.montrer(nil) }) {
            TitrePanneau(Textes.Compte.titre).padding(.bottom, 8)
            if let societes = espace.accueil?.societes, societes.count > 1 {
                ForEach(societes) { s in
                    Rond(texte: s.nom, coche: s.id == espace.societe?.id) { espace.changerSociete(s) }
                }
            }
            ligne(.cloche, Textes.Compte.rappel, Textes.Rappels.nom(espace.rappel)) { espace.montrer(.rappel) }
            Trait()
            if let ouvert = espace.accueil?.ouvertLe {
                ligne(.telephone, Textes.Compte.telephone, Textes.Compte.ouvertLe(ouvert), nil)
                Trait()
            }
            ligne(.cadenas, Textes.Compte.confidentialite, "") { ouvrir(Adresses.confidentialite) }
            Trait()
            ligne(.question, Textes.Compte.aide, "") { ouvrir(Adresses.aide) }
            Trait()
            ligne(.sortie, Textes.Compte.fermerAcces, "") { espace.montrer(.fermerAcces) }
        } boutons: {}
    }

    @ViewBuilder private func ligne(_ i: Icone, _ nom: String, _ valeur: String, _ faire: (() -> Void)?) -> some View {
        let contenu = HStack(spacing: 13) {
            Pastille(icone: i.rawValue, cote: 36)
            NomEtSous(nom: nom, sous: valeur)
            Spacer(minLength: 8)
            if faire != nil { Chevron() }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 56)
        .accessibilityElement(children: .combine)
        if let faire { Button(action: faire) { contenu }.buttonStyle(BoutonLigne()).accessibilityAddTraits(.isButton) } else { contenu }
    }
}

/// Les pages publiques de NumetiKab.
enum Adresses {
    static let confidentialite = URL(string: "https://numetikab.fr/confidentialite")!
    static let aide = URL(string: "https://numetikab.fr/aide")!
    static let boutique = URL(string: "itms-apps://apps.apple.com")!
}

/// Partir : sur ce téléphone seulement, ou partout.
struct PanneauFermer: View {
    let espace: Espace
    @State private var partout = false

    var body: some View {
        PanneauBas(fermer: { espace.montrer(nil) }, choix: AnyHashable(partout)) {
            TitrePanneau(Textes.Compte.fermerTitre).padding(.bottom, 6)
            Rond(texte: Textes.Compte.fermerIci, coche: !partout) { withAnimation(espace.mouvement(.bref)) { partout = false } }
            Rond(texte: Textes.Compte.fermerPartout, coche: partout) { withAnimation(espace.mouvement(.bref)) { partout = true } }
            Text(partout ? Textes.Compte.fermerPartoutSous(espace.cabinet) : Textes.Compte.fermerIciSous)
                .texte(15, .regular, .encreDouce).lineSpacing(2)
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
                .background(partout ? Color.ambrePale : .fond, in: .rect(cornerRadius: 14))
                .padding(.top, 8)
            if espace.file.enAttente > 0 { Avertissement(alertes: PasserOutre.fermer(enAttente: espace.file.enAttente)).padding(.top, 10) }
        } boutons: {
            Button(Textes.Compte.fermerAcces) { Task { await espace.fermerAcces(partout: partout) } }
                .buttonStyle(BoutonPrincipal())
                .disabled(espace.occupe)
        }
    }
}
