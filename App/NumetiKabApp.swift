import Ecrans
import Noyau
import SwiftUI
import Telephone

@main
struct NumetiKabApp: App {
    @UIApplicationDelegateAdaptor(Facteur.self) private var facteur
    @State private var depart: Depart
    @State private var reseau = Reseau()
    @Environment(\.scenePhase) private var phase

    init() {
        Polices.installer()
        let depart = Depart()
        _depart = State(initialValue: depart)
        Facteur.enFond = { await depart.espace.envoyerSansOuvrir() }
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if CommandLine.arguments.contains("-seance") { SeancePhoto() } else { application }
            #else
            application
            #endif
        }
    }

    private var application: some View {
        Racine(depart.espace)
            .task { await reseau.guetter() }
            .onChange(of: reseau.present) { depart.espace.changerReseau(reseau.present) }
            .onChange(of: ObjectIdentifier(depart.espace), initial: true) {
                facteur.espace = depart.espace
                depart.espace.changerReseau(reseau.present)
            }
            .onChange(of: depart.espace.porte) { depart.revenir() }
            .onChange(of: phase) { if phase != .active { depart.preter() } }
    }
}
