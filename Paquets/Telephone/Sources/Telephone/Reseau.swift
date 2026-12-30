import Ecrans
import Network
import Observation

/// Y a-t-il du réseau ? Les envois attendent quand il n'y en a pas.
@Observable
public final class Reseau {
    @ObservationIgnored private let _$observationRegistrar = Annonceur()
    public private(set) var present = true
    @ObservationIgnored private let guetteur = NWPathMonitor()

    public init() {}

    /// À lancer une fois, tant que l'application est ouverte.
    public func guetter() async {
        for await chemin in guetteur {
            present = chemin.status == .satisfied
        }
    }
}
