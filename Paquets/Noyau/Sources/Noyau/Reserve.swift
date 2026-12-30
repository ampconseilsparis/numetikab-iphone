import Foundation

/// Ce que le client a fait et que le cabinet n'a pas encore reçu. Gardé sur l'iPhone : l'application peut se fermer, rien n'est perdu.
/// « Partager » écrit au même endroit : chaque papier a donc ses propres fichiers, et l'un ne gêne pas l'autre.
public struct Reserve: Sendable {
    public struct Garde: Codable, Hashable, Sendable {
        public var envoi: Envoi
        public var depot: Depot
        public var le: Date
    }

    /// La société ouverte dans l'application.
    public struct Ici: Codable, Hashable, Sendable {
        public var societe: Societe.ID
        public var nom: String
        /// Le nom du cabinet : si l'accès se ferme, il faut encore pouvoir dire à qui écrire.
        public var cabinet: String?

        public init(societe: Societe.ID, nom: String, cabinet: String? = nil) {
            self.societe = societe
            self.nom = nom
            self.cabinet = cabinet
        }
    }

    private let dossier: URL

    public init(dossier: URL) { self.dossier = dossier }

    // MARK: Les papiers

    public func garder(_ envoi: Envoi, _ depot: Depot, le: Date = .now) throws {
        try ouvrir()
        // L'original d'abord : une fiche sans son papier ne servirait à rien.
        try depot.fichier.write(to: original(envoi.id), options: .atomic)
        try JSONEncoder().encode(Garde(envoi: envoi, depot: depot, le: le)).write(to: fiche(envoi.id), options: .atomic)
    }

    /// Du plus ancien au plus récent. `sauf` : ceux qu'on a déjà en main.
    public func papiers(sauf connus: Set<Envoi.ID> = []) -> [Garde] {
        let fichiers = (try? FileManager.default.contentsOfDirectory(at: dossier, includingPropertiesForKeys: nil)) ?? []
        return fichiers.compactMap { f -> Garde? in
            let id = f.deletingPathExtension().lastPathComponent
            return f.pathExtension == "fiche" && !connus.contains(id) ? papier(id) : nil
        }
        .sorted { ($0.le, $0.envoi.id) < ($1.le, $1.envoi.id) }
    }

    /// Un seul, avec son original.
    public func papier(_ id: Envoi.ID) -> Garde? {
        guard let ecrit = try? Data(contentsOf: fiche(id)), var garde = try? JSONDecoder().decode(Garde.self, from: ecrit),
              let papier = try? Data(contentsOf: original(id), options: .alwaysMapped) else { return nil }
        garde.depot.fichier = papier
        return garde
    }

    public func oublier(_ id: Envoi.ID) {
        // La fiche d'abord : sans elle, l'original ne compte plus.
        for f in [fiche(id), original(id)] { try? FileManager.default.removeItem(at: f) }
    }

    /// Où est l'original : l'iPhone en dessine la première page.
    public func original(_ id: Envoi.ID) -> URL { dossier.appending(path: id + ".original") }

    // MARK: Des photos prises, et pas encore envoyées

    /// L'application peut se fermer entre deux pages, ou au milieu d'une rafale. Chaque pile a son dossier : l'une n'efface pas l'autre.
    public func poser(_ photo: Data, _ nom: String, dans pile: UUID) throws {
        let ou = dossier(pile).appending(path: nom + ".photo")
        guard !FileManager.default.fileExists(atPath: ou.path(percentEncoded: false)) else { return }
        try FileManager.default.createDirectory(at: dossier(pile), withIntermediateDirectories: true)
        try photo.write(to: ou, options: .atomic)
    }

    public func photo(_ nom: String, dans pile: UUID) -> Data? { try? Data(contentsOf: dossier(pile).appending(path: nom + ".photo")) }

    /// Ce que sont ces photos, dans l'ordre.
    public func noter(_ contenu: some Encodable, dans pile: UUID) throws {
        try FileManager.default.createDirectory(at: dossier(pile), withIntermediateDirectories: true)
        try JSONEncoder().encode(contenu).write(to: fichePile(pile), options: .atomic)
    }

    public func piles<Contenu: Decodable>(_ type: Contenu.Type) -> [(id: UUID, contenu: Contenu)] {
        let dossiers = (try? FileManager.default.contentsOfDirectory(at: enMain, includingPropertiesForKeys: nil)) ?? []
        return dossiers.compactMap { d in
            guard let id = UUID(uuidString: d.lastPathComponent), let ecrit = try? Data(contentsOf: fichePile(id)),
                  let contenu = try? JSONDecoder().decode(type, from: ecrit) else { return nil }
            return (id, contenu)
        }
    }

    /// Elles sont parties, ou il n'en veut plus.
    public func lever(_ pile: UUID) { try? FileManager.default.removeItem(at: dossier(pile)) }

    // MARK: Chez qui

    /// « Partager » le lit : elle sait ainsi chez qui va un papier, même sans réseau. Vide tant que personne n'est entré sur cet iPhone.
    public var ici: Ici? { (try? Data(contentsOf: chez)).flatMap { try? JSONDecoder().decode(Ici.self, from: $0) } }

    public func retenir(_ i: Ici) {
        guard i != ici else { return }
        try? ouvrir()
        try? JSONEncoder().encode(i).write(to: chez, options: .atomic)
    }

    // MARK: Les réponses

    public func garder(_ reponses: [Reponse]) throws {
        try ouvrir()
        try JSONEncoder().encode(reponses).write(to: carnet, options: .atomic)
    }

    public func reponses() -> [Reponse] {
        guard let ecrit = try? Data(contentsOf: carnet) else { return [] }
        return (try? JSONDecoder().decode([Reponse].self, from: ecrit)) ?? []
    }

    // MARK: Une seule fois

    /// Lui a-t-on déjà demandé quand lui rappeler ses papiers ?
    public var rappelPropose: Bool { FileManager.default.fileExists(atPath: propose.path(percentEncoded: false)) }
    public func proposerRappel() {
        try? ouvrir()
        try? Data().write(to: propose)
    }

    /// Le client ferme son accès : rien ne reste.
    public func vider() { try? FileManager.default.removeItem(at: dossier) }

    // MARK: Où

    private var enMain: URL { dossier.appending(path: "en-main") }
    private func dossier(_ pile: UUID) -> URL { enMain.appending(path: pile.uuidString) }
    private func fichePile(_ pile: UUID) -> URL { dossier(pile).appending(path: "pile.json") }
    private var carnet: URL { dossier.appending(path: "reponses.json") }
    private var propose: URL { dossier.appending(path: "rappel-propose") }
    private var chez: URL { dossier.appending(path: "chez.json") }
    private func fiche(_ id: Envoi.ID) -> URL { dossier.appending(path: id + ".fiche") }
    private func ouvrir() throws { try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true) }
}
