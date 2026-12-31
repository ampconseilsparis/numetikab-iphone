import Noyau
import SwiftUI

/// L'appareil photo : le vrai, ou celui de la démonstration, qui dessine ses papiers.
public protocol Appareil: AnyObject {
    /// Faux si l'iPhone le refuse.
    func ouvrir() async -> Bool
    func fermer()
    /// La photo part toute seule quand le papier ne bouge plus.
    var seul: Bool { get }
    /// Ce qu'il a sous les yeux, à chaque changement.
    func voir(_ sujet: Sujet) -> AsyncStream<Vus>
    func prendre(_ sujet: Sujet) async -> [Cliche]
    /// À la suite : la photo est prise, l'appareil reste ouvert pour la prochaine, et la lecture se fait derrière. Vide si rien n'a été pris.
    func enchainer(_ sujet: Sujet) async -> Instantane?
    /// Lit des fichiers choisis dans les photos ou dans Fichiers.
    func lire(_ fichiers: [Data], _ sujet: Sujet, origine: Papier.Origine) async -> [Cliche]
    /// Dans la démonstration, le fichier est déjà choisi. Vide avec le vrai appareil : l'iPhone ouvre sa liste.
    func echantillon(_ sujet: Sujet, origine: Papier.Origine) -> [Cliche]?
    /// Ce qu'il voit, sur tout l'écran. `cadre` : où se pose le papier, compté depuis le coin de l'écran. Éteint, il ne montre rien.
    func image(_ sujet: Sujet, _ lumiere: Lumiere, cadre: CGRect) -> AnyView
}

/// Ce que l'appareil a sous les yeux.
public nonisolated struct Vus: Hashable, Sendable {
    /// Combien de papiers ne bougent plus.
    public var nets: Int
    /// Un montant s'y lit, ou le nom de ce que c'est. Faux : c'est peut-être un livre, ou un écran. Rien : il n'a pas encore lu.
    public var reconnus: Bool?

    public init(_ nets: Int, reconnus: Bool? = true) {
        self.nets = nets
        self.reconnus = reconnus
    }
}

/// Ce que le client photographie.
public struct Sujet: Hashable, Sendable {
    public enum Quoi: Hashable, Sendable {
        /// Les paiements qui attendent, dans l'ordre de la liste. Le premier est celui qu'il a touché.
        case papiers([Paiement.ID])
        case geste(Geste.ID)
        case courrier
        case stock
    }

    public var quoi: Quoi
    /// Les fournisseurs attendus : leur nom se reconnaît mieux quand on le cherche.
    public var connus: [String]
    /// Combien de papiers sont déjà pris, avant celui-ci.
    public var papier: Int
    /// Quelle page de ce papier.
    public var page: Int
    /// Il enchaîne les papiers : plusieurs peuvent être posés côte à côte.
    public var coteACote: Bool
    /// La photo d'avant se lit encore : on ne sait pas si c'est sa suite, ou un autre papier.
    public var enLecture: Bool
    /// Combien de fois il a déjà recommencé.
    public var essai: Int
}

/// Un papier pris ou choisi : l'original, et ce que le téléphone y a lu.
public nonisolated struct Cliche: Hashable, Sendable {
    public var fichier: Data
    public var lecture: Lecture
    /// Tout ce qui est écrit dessus, de haut en bas : plusieurs pages se relisent comme un seul papier.
    public var lignes: [String]
    public var origine: Papier.Origine
    public var pages: Int
    /// Illisible, trop lourd : on le dit tout de suite, sans attendre le cabinet.
    public var refus: Envoi.Refus?
    /// Où sont le nom, la date et le total sur la photo, entre 0 et 1, depuis le haut à gauche.
    public var mots: [CGRect]

    public init(
        fichier: Data = Data(), lecture: Lecture, lignes: [String] = [], origine: Papier.Origine = .photo, pages: Int = 1, refus: Envoi.Refus? = nil, mots: [CGRect] = []
    ) {
        self.fichier = fichier
        self.lecture = lecture
        self.lignes = lignes
        self.origine = origine
        self.pages = pages
        self.refus = refus
        self.mots = mots
    }

    public static func == (a: Cliche, b: Cliche) -> Bool {
        a.fichier == b.fichier && a.lecture == b.lecture && a.lignes == b.lignes && a.origine == b.origine && a.pages == b.pages && a.refus == b.refus && a.mots == b.mots
    }

    /// Deux clichés pareils ont les mêmes mots : inutile de les compter.
    public func hash(into h: inout Hasher) {
        h.combine(fichier)
        h.combine(lecture)
        h.combine(lignes)
        h.combine(pages)
    }
}

/// Une photo qui vient d'être prise : ce qu'on en voit déjà, et ce que le téléphone finit d'y lire.
public nonisolated struct Instantane: Sendable {
    public var apercu: Cliche
    public var lecture: Task<[Cliche], Never>

    public init(apercu: Cliche, lecture: Task<[Cliche], Never>) {
        self.apercu = apercu
        self.lecture = lecture
    }
}

/// Un mail écrit d'avance : le client le relit et l'envoie depuis sa boîte.
public struct Courriel: Hashable, Sendable {
    public var a: String
    public var objet: String
    public var corps: String
}

/// Ce que l'application demande à l'iPhone, en dehors de ses écrans.
public struct Services {
    /// Ce que sait faire cet iPhone : le visage, le doigt, ou seulement son code.
    public var moyen: Textes.Acces.Moyen
    /// Reconnaît la personne. Faux si elle renonce.
    public var reconnaitre: @MainActor () async -> Bool
    /// Ouvre le mail tout prêt. Vrai s'il est parti.
    public var ecrire: @MainActor (Courriel) async -> Bool
    /// Garde les prochains rappels sur l'iPhone. Vrai à la fin si le client vient de choisir : l'iPhone peut lui poser la question.
    public var rappeler: @MainActor (Programme, Bool) async -> Void
    /// L'iPhone laisse-t-il passer les messages ? Vide tant qu'il ne l'a pas demandé.
    public var permis: @MainActor () async -> Bool?
    public var copier: @MainActor (String) -> Void
    /// Ouvre une page dans l'application, et attend qu'il la ferme.
    public var ouvrir: @MainActor (URL) async -> Void
    /// Ouvre la feuille de partage de l'iPhone avec ces fichiers, et attend qu'il ait choisi ou renoncé.
    public var partager: @MainActor ([URL]) async -> Void
    /// Laisse finir ce travail, même quand l'application n'est plus à l'écran.
    public var finir: @MainActor (@escaping @MainActor () async -> Void) -> Void

    public init(
        moyen: Textes.Acces.Moyen = .visage, reconnaitre: @escaping @MainActor () async -> Bool, ecrire: @escaping @MainActor (Courriel) async -> Bool,
        rappeler: @escaping @MainActor (Programme, Bool) async -> Void, permis: @escaping @MainActor () async -> Bool? = { true },
        copier: @escaping @MainActor (String) -> Void, ouvrir: @escaping @MainActor (URL) async -> Void = { _ in },
        partager: @escaping @MainActor ([URL]) async -> Void = { _ in },
        finir: @escaping @MainActor (@escaping @MainActor () async -> Void) -> Void = { _ in }
    ) {
        self.moyen = moyen
        self.reconnaitre = reconnaitre
        self.ecrire = ecrire
        self.rappeler = rappeler
        self.permis = permis
        self.copier = copier
        self.ouvrir = ouvrir
        self.partager = partager
        self.finir = finir
    }

    /// Tout va toujours bien : pour la démonstration.
    public static let demonstration = Services(reconnaitre: { true }, ecrire: { _ in true }, rappeler: { _, _ in }, copier: { _ in })
}
