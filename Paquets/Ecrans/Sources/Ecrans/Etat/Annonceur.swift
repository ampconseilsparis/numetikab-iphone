import Observation

/// Prévient les vues juste après un changement. Celui que pose `@Observable` les prévient juste avant.
///
/// Quand un deuxième changement suit de près le premier, SwiftUI redessine des vues au moment même où il apprend le second. Prévenue avant,
/// une vue relit l'ancienne valeur et n'en sait plus jamais rien : une moitié de l'écran ne suit pas. Prévenue après, elle ne peut lire que la nouvelle.
/// Il suffit de l'écrire dans la classe, sous ce nom : `@Observable` le prend à la place du sien.
public nonisolated struct Annonceur: Sendable {
    private let registre = ObservationRegistrar()

    public init() {}

    public func access<Sujet: Observable, Valeur>(_ sujet: Sujet, keyPath: KeyPath<Sujet, Valeur>) {
        registre.access(sujet, keyPath: keyPath)
    }

    public func willSet<Sujet: Observable, Valeur>(_ sujet: Sujet, keyPath: KeyPath<Sujet, Valeur>) {}

    public func didSet<Sujet: Observable, Valeur>(_ sujet: Sujet, keyPath: KeyPath<Sujet, Valeur>) {
        registre.withMutation(of: sujet, keyPath: keyPath) {}
    }

    public func withMutation<Sujet: Observable, Valeur, Rendu>(of sujet: Sujet, keyPath: KeyPath<Sujet, Valeur>, _ changer: () throws -> Rendu) rethrows -> Rendu {
        let rendu = try changer()
        didSet(sujet, keyPath: keyPath)
        return rendu
    }
}
