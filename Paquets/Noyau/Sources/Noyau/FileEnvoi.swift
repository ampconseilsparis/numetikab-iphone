import Foundation

/// Un papier en route vers le cabinet. Son identifiant est son empreinte : le même fichier ne part jamais deux fois.
public struct Envoi: Codable, Hashable, Sendable, Identifiable {
    public enum Etat: Codable, Hashable, Sendable {
        case attend
        case part(Double)
        case recu
        case refuse(Refus)
    }

    public enum Refus: String, Codable, Hashable, Sendable {
        case tropLourd = "trop_lourd"
        case tropDePages = "trop_de_pages"
        case vide
        /// Répondu par le cabinet : la photo ne se lit pas.
        case illisible
    }

    public let id: String
    public var nom: String
    public var octets: Int
    public var pages: Int
    /// Le paiement auquel il répond, si le client l'a envoyé depuis une ligne.
    public var paiement: Paiement.ID?
    public var etat: Etat
    public var essais: Int
    /// Pas avant cette heure-là.
    public var reprise: Date?

    public init(empreinte: String, nom: String, octets: Int, pages: Int = 1, paiement: Paiement.ID? = nil) {
        id = empreinte
        self.nom = nom
        self.octets = octets
        self.pages = pages
        self.paiement = paiement
        etat = .attend
        essais = 0
        reprise = nil
    }
}

/// La file des envois. Elle survit à la fermeture de l'application et reprend quand le réseau revient.
public struct FileEnvoi: Codable, Hashable, Sendable {
    public static let octetsMax = 20_000_000
    public static let pagesMax = 40
    /// Cinq secondes, puis de plus en plus rarement, jusqu'à un essai par quart d'heure.
    static let attentes: [TimeInterval] = [5, 15, 60, 300, 900]

    public private(set) var envois: [Envoi] = []

    public init() {}

    public enum Ajout: Hashable, Sendable {
        case accepte
        case dejaEnvoye
        case refuse(Envoi.Refus)
    }

    public mutating func ajouter(_ envoi: Envoi) -> Ajout {
        if let i = envois.firstIndex(where: { $0.id == envoi.id }) {
            guard case .refuse(.illisible) = envois[i].etat else { return .dejaEnvoye }
            return .refuse(.illisible)
        }
        if envoi.octets <= 0 { return .refuse(.vide) }
        if envoi.octets > Self.octetsMax { return .refuse(.tropLourd) }
        if envoi.pages > Self.pagesMax { return .refuse(.tropDePages) }
        envois.append(envoi)
        return .accepte
    }

    /// Le prochain à partir : un seul à la fois, dans l'ordre où ils ont été pris.
    public func prochain(a maintenant: Date, reseau: Bool) -> Envoi? {
        guard reseau, !envois.contains(where: { if case .part = $0.etat { true } else { false } }) else { return nil }
        return envois.first { $0.etat == .attend && ($0.reprise ?? .distantPast) <= maintenant }
    }

    public mutating func avance(_ id: Envoi.ID, _ part: Double) { changer(id) { $0.etat = .part(min(1, max(0, part))) } }
    public mutating func recu(_ id: Envoi.ID) { changer(id) { $0.etat = .recu } }
    public mutating func refuse(_ id: Envoi.ID, _ raison: Envoi.Refus) { changer(id) { $0.etat = .refuse(raison) } }

    public mutating func echoue(_ id: Envoi.ID, a maintenant: Date) {
        changer(id) {
            $0.etat = .attend
            $0.reprise = maintenant.addingTimeInterval(Self.attentes[min($0.essais, Self.attentes.count - 1)])
            $0.essais += 1
        }
    }

    /// Le réseau revient : on n'attend plus.
    public mutating func reprendre() {
        for i in envois.indices where envois[i].etat == .attend { envois[i].reprise = nil }
    }

    /// L'application a été fermée au milieu d'un envoi : il repart du début.
    public mutating func rouvrir() {
        for i in envois.indices {
            if case .part = envois[i].etat { envois[i].etat = .attend }
        }
    }

    public mutating func oublier(_ id: Envoi.ID) { envois.removeAll { $0.id == id } }

    public var enAttente: Int {
        envois.reduce(0) { n, e in
            switch e.etat {
            case .attend, .part: n + 1
            default: n
            }
        }
    }

    private mutating func changer(_ id: Envoi.ID, _ f: (inout Envoi) -> Void) {
        guard let i = envois.firstIndex(where: { $0.id == id }) else { return }
        f(&envois[i])
    }
}
