import Foundation

/// Un papier en route vers le cabinet. Son identifiant est son empreinte : le même fichier ne part jamais deux fois.
public struct Envoi: Codable, Hashable, Sendable, Identifiable {
    public enum Etat: Codable, Hashable, Sendable {
        case attend
        case part(Double)
        case recu
        case refuse(Refus)
    }

    public enum Refus: String, Codable, Hashable, Sendable, Error {
        case tropLourd = "trop_lourd"
        case tropDePages = "trop_de_pages"
        case vide
        /// Répondu par le cabinet : la photo ne se lit pas.
        case illisible
        /// Le cabinet n'en veut pas, et n'en voudra pas davantage plus tard : cette société n'est plus la sienne.
        case pasPris = "pas_pris"
    }

    public let id: String
    public var nom: String
    public var octets: Int
    public var pages: Int
    public var etat: Etat
    public var essais: Int
    /// Pas avant cette heure-là.
    public var reprise: Date?

    /// Pas encore arrivé au cabinet.
    public var enCours: Bool {
        switch etat {
        case .attend, .part: true
        case .recu, .refuse: false
        }
    }

    public init(empreinte: String, nom: String, octets: Int, pages: Int = 1) {
        id = empreinte
        self.nom = nom
        self.octets = octets
        self.pages = pages
        etat = .attend
        essais = 0
        reprise = nil
    }
}

/// La file des envois. `Reserve` garde ce qui attend quand l'application se ferme.
public struct FileEnvoi: Hashable, Sendable {
    public static let octetsMax = 25_000_000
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
            if case .refuse(let raison) = envois[i].etat { return .refuse(raison) }
            return .dejaEnvoye
        }
        if envoi.octets <= 0 { return .refuse(.vide) }
        if envoi.octets > Self.octetsMax { return .refuse(.tropLourd) }
        if envoi.pages > Self.pagesMax { return .refuse(.tropDePages) }
        envois.append(envoi)
        return .accepte
    }

    /// Le prochain à partir : un seul à la fois, dans l'ordre où ils ont été pris.
    public func prochain(a maintenant: Date, reseau: Bool) -> Envoi? {
        guard reseau, !part else { return nil }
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

    /// Quand réessayer. Vide si rien n'attend, ou si un papier est déjà en route.
    public var prochaineReprise: Date? {
        guard !part else { return nil }
        return envois.filter { $0.etat == .attend }.map { $0.reprise ?? .distantPast }.min()
    }

    public mutating func oublier(_ id: Envoi.ID) { envois.removeAll { $0.id == id } }

    public var enAttente: Int { envois.count(where: \.enCours) }
    /// Un papier est en route, là, maintenant.
    public var part: Bool { envois.contains { if case .part = $0.etat { true } else { false } } }

    public subscript(_ id: Envoi.ID) -> Envoi? { envois.first { $0.id == id } }

    private mutating func changer(_ id: Envoi.ID, _ f: (inout Envoi) -> Void) {
        guard let i = envois.firstIndex(where: { $0.id == id }) else { return }
        f(&envois[i])
    }
}
