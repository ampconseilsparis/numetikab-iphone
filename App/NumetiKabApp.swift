import Ecrans
import SwiftUI

@main
struct NumetiKabApp: App {
    init() { Polices.installer() }

    var body: some Scene {
        WindowGroup { Essai() }
    }
}
