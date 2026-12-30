import Noyau
import SwiftUI

/// La petite fenêtre qui s'ouvre par « Partager », puis NumetiKab : le papier part, et on retourne à ses mails.
public struct RacinePartage: View {
    private let espace: Espace

    public init(_ espace: Espace) { self.espace = espace }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            FondNuit()
            Faisceau().padding(.leading, 48).padding(.top, 128)
            VStack(spacing: 0) {
                Bande(espace: espace).zIndex(1)
                ZStack {
                    if espace.porte == .ouverte {
                        ScenePhoto(espace: espace)
                    } else {
                        PanneauPasEntre(espace: espace)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .environment(\.pose, espace.fige)
        .sensoryFeedback(.success, trigger: espace.reussites)
        .preferredColorScheme(.light)
    }
}

/// Personne n'est encore entré dans NumetiKab sur cet iPhone.
private struct PanneauPasEntre: View {
    let espace: Espace

    var body: some View {
        PanneauBas {
            Text(Textes.Partage.pasEntre).texte(15.5, .regular, .encreDouce).lineSpacing(2)
        } boutons: {
            CoteACote {
                Button(Textes.fermer) { espace.partage?.revenir() }.buttonStyle(BoutonSecond())
                Button(Textes.Partage.ouvrir) { espace.partage?.ouvrir() }.buttonStyle(BoutonPrincipal())
            }
        }
    }
}

extension Espace {
    /// Un document partagé depuis une autre application : il est lu et rangé tout de suite.
    public func partager(_ fichiers: [Data], revenir: @escaping () -> Void, ouvrir: @escaping () -> Void) async {
        partage = Partage(revenir: revenir, ouvrir: ouvrir)
        guard porte == .ouverte else { return }
        prise = Prise(but: .papier(nil), etape: .lit)
        lampe = .prise
        if etat != .pret { await charger() }
        let cliches = fichiers.isEmpty ? appareil.echantillon(sujet, origine: .partage) ?? [] : await appareil.lire(fichiers, origine: .partage)
        await recevoir(cliches)
    }
}
