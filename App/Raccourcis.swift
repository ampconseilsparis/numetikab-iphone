import AppIntents
import Ecrans
import Telephone

/// Depuis Siri, la recherche de l'iPhone, ou le bouton Action : l'appareil photo s'ouvre, sans passer par la liste.
nonisolated struct PrendreUnePhoto: AppIntent {
    static let title: LocalizedStringResource = "Prendre une photo"
    static let supportedModes: IntentModes = .foreground

    @MainActor func perform() async throws -> some IntentResult {
        Facteur.courant?.prendre(.photo)
        return .result()
    }
}

nonisolated struct PoserUneQuestion: AppIntent {
    static let title: LocalizedStringResource = "Poser une question"
    static let supportedModes: IntentModes = .foreground

    @MainActor func perform() async throws -> some IntentResult {
        Facteur.courant?.prendre(.question)
        return .result()
    }
}

nonisolated struct Raccourcis: AppShortcutsProvider {
    static let shortcutTileColor = ShortcutTileColor.navy

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PrendreUnePhoto(),
            phrases: ["Prendre une photo avec \(.applicationName)", "Envoyer une facture avec \(.applicationName)", "Photographier une facture avec \(.applicationName)"],
            shortTitle: "Prendre une photo", systemImageName: "doc.viewfinder"
        )
        AppShortcut(
            intent: PoserUneQuestion(),
            phrases: ["Poser une question avec \(.applicationName)", "Écrire à mon comptable avec \(.applicationName)"],
            shortTitle: "Poser une question", systemImageName: "bubble.left.fill"
        )
    }
}
