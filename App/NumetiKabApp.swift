import Ecrans
import Noyau
import SwiftUI
import Telephone

@main
struct NumetiKabApp: App {
    @State private var espace: Espace
    @State private var reseau = Reseau()

    init() {
        Polices.installer()
        _espace = State(initialValue: Depart.espace())
    }

    var body: some Scene {
        WindowGroup {
            Racine(espace)
                .task { await reseau.guetter() }
                .onChange(of: reseau.present) { espace.changerReseau(reseau.present) }
        }
    }
}
