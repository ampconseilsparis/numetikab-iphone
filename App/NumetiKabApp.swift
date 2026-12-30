import Ecrans
import Noyau
import SwiftUI
import Telephone

@main
struct NumetiKabApp: App {
    @UIApplicationDelegateAdaptor(Facteur.self) private var facteur
    @State private var espace: Espace
    @State private var reseau = Reseau()

    init() {
        Polices.installer()
        _espace = State(initialValue: Depart.espace())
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
        Racine(espace)
            .task { await reseau.guetter() }
            .onChange(of: reseau.present) { espace.changerReseau(reseau.present) }
            .onAppear { facteur.espace = espace }
    }
}
