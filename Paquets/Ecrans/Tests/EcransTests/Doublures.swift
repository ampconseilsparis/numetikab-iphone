import Demonstration
import Ecrans
import Foundation
import Noyau
import SwiftUI

/// Le cabinet de la démonstration. On peut le couper, et il note ce qu'il reçoit. Il a une deuxième société, toute vide.
actor SourceDEssai: Source {
    private struct Coupee: Error {}
    private struct Illisible: Error {}
    /// Les rubriques qui ne servent pas à envoyer un papier ne se lisent plus.
    private var brouillees = false

    private let cabinet: SourceExemple
    private var coupee = false
    private var refus: Envoi.Refus?
    private var ailleurs = false
    private var ferme = false
    private var difficile = false
    private(set) var deposes: [Depot] = []
    private(set) var reponses: [Reponse.Quoi] = []
    private(set) var iphones: [AdresseIphone] = []
    private(set) var clesEffacees = false
    /// Les vrais fichiers qu'il garde, ce qu'il répond à un fichier de l'année, et ce qu'il dit à la place de la démonstration.
    private var originaux: [PieceRangee: Data] = [:]
    private(set) var ouverts: [PieceRangee] = []
    private var lu: FichierLu?
    private var autreManque: Manque?
    private var autreGestion: Gestion?
    private var societe: Societe?
    /// Le vrai cabinet ne montre rien tant que son visage n'est pas reconnu.
    private var verrouille = false
    private var devantLaPorte: [CheckedContinuation<Void, Never>] = []

    init() throws {
        let exemples = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../Exemples").standardizedFileURL
        cabinet = try SourceExemple(dossier: exemples, lenteur: 0)
    }

    func couper(_ oui: Bool) { coupee = oui }
    func refuser(_ r: Envoi.Refus?) { refus = r }
    func fermer() { ferme = true }
    func brouiller(_ oui: Bool) { brouillees = oui }
    func oublier() { clesEffacees = true }
    func verrouiller() { verrouille = true }
    func reconnaitre() {
        verrouille = false
        devantLaPorte.forEach { $0.resume() }
        devantLaPorte = []
    }
    /// Le cabinet ne prend plus aucune réponse.
    func nePrendRien() { difficile = true }
    func garder(_ fichiers: [PieceRangee: Data]) { originaux = fichiers }
    func lire(_ f: FichierLu) { lu = f }
    /// Un vrai client : sa société, son année et son argent.
    func accueillir(_ s: Societe, _ m: Manque? = nil, _ g: Gestion? = nil) {
        societe = s
        autreManque = m
        autreGestion = g
    }
    private func joindre() throws {
        if ferme { throw AccesFerme() }
        if coupee { throw Coupee() }
    }

    func accueil() async throws -> Accueil {
        if verrouille { await withCheckedContinuation { devantLaPorte.append($0) } }
        try joindre()
        var a = try await cabinet.accueil()
        if let societe { a.societes[0] = societe }
        var autre = a.societes[0]
        autre.id = "snack-lune"
        autre.nom = "Snack Lune"
        a.societes.append(autre)
        return a
    }

    func choisir(_ societe: Societe.ID) { ailleurs = societe == "snack-lune" }

    func manque() async throws -> Manque {
        try joindre()
        if ailleurs { return Manque(societe: "snack-lune") }
        if let autreManque { return autreManque }
        return await cabinet.manque()
    }

    func papiers() async throws -> [Papier] {
        try joindre()
        if ailleurs { return [] }
        return try await cabinet.papiers()
    }

    private func lisible() throws { if brouillees { throw Illisible() } }

    func documents() async throws -> Documents {
        try joindre()
        try lisible()
        var d = try await cabinet.documents()
        for i in d.documents.indices where originaux[.document(d.documents[i].id)] != nil { d.documents[i].fichier = true }
        return d
    }

    func conversation() async throws -> Conversation {
        try joindre()
        try lisible()
        return try await cabinet.conversation()
    }

    func gestion() async throws -> Gestion {
        try joindre()
        try lisible()
        if ailleurs { return Gestion(societe: "snack-lune") }
        if let autreGestion { return autreGestion }
        return try await cabinet.gestion()
    }

    func original(_ piece: PieceRangee) async throws -> Data {
        try joindre()
        ouverts.append(piece)
        guard let f = originaux[piece] else { throw PasPris() }
        return f
    }

    var pagesLues: Set<Int> = []
    var pageDuService: URL?
    func passerParLeService(_ page: URL) { pageDuService = page }

    func contenu(_ document: ASigner.ID) async throws -> Data {
        try joindre()
        return try await cabinet.contenu(document)
    }

    func lues(_ document: ASigner.ID, _ pages: Set<Int>) async throws -> Bool {
        try joindre()
        pagesLues = pages
        return true
    }

    func pageOuSigner(_ document: ASigner.ID) async throws -> URL? {
        try joindre()
        return pageDuService
    }

    func deposer(_ envoi: Envoi.ID, _ depot: Depot) async throws -> Recu {
        try joindre()
        if let refus { throw refus }
        deposes.append(depot)
        if let lu, depot.genre == .annee {
            autreManque?.recevoir(.fichier(lu), depot)
            return .fichier(lu)
        }
        return try await cabinet.deposer(envoi, depot)
    }

    func suivre(_ papier: Papier.ID) async -> AsyncStream<Papier> { await cabinet.suivre(papier) }
    func nouvelles() async -> AsyncStream<Nouvelle> { await cabinet.nouvelles() }

    func chercher(_ paiement: Paiement.ID) async throws -> Recherche {
        try joindre()
        return await cabinet.chercher(paiement)
    }

    func repondre(_ reponse: Reponse) async throws {
        try joindre()
        if difficile { throw PasPris() }
        reponses.append(reponse.quoi)
        await cabinet.repondre(reponse)
    }

    func demander(_ question: String, id: Message.ID) async throws -> Message {
        try joindre()
        return await cabinet.demander(question, id: id)
    }

    private(set) var vues: [Message.ID] = []
    func lue(_ message: Message.ID) async throws {
        try joindre()
        vues.append(message)
        await cabinet.lue(message)
    }

    func joindre(_ iphone: AdresseIphone) async throws {
        try joindre()
        iphones.append(iphone)
    }

    func envoyerCode(_ mail: String) async throws {
        try joindre()
        await cabinet.envoyerCode(mail)
    }

    func entrer(_ mail: String, code: String) async throws(Refus) {
        if coupee { throw .horsLigne }
        try await cabinet.entrer(mail, code: code)
    }

    func fermerAcces(partout: Bool) async throws {
        try joindre()
        await cabinet.fermerAcces(partout: partout)
    }
}

/// L'appareil photo : l'essai choisit ce qu'il voit, et quand il a fini de lire.
@MainActor final class AppareilDEssai: Appareil {
    /// Ce qui est devant lui. Chaque photo en emporte un, dans l'ordre.
    var devant: [Cliche] = []
    var lent = false
    var seul = false
    /// Il sait ce que c'est, ou c'est peut-être un livre. Rien : il n'a pas encore lu.
    var reconnus: Bool? = true
    /// Tout ce qui est devant tient sur une seule photo.
    var ensemble = false
    /// L'iPhone le refuse.
    var coupe = false
    private(set) var allume = false
    private var retenus: [CheckedContinuation<Void, Never>] = []

    /// Combien de photos se lisent encore.
    var enLecture: Int { retenus.count }

    /// Les plus anciennes sont lues d'abord.
    func rendre(_ n: Int = .max) {
        let rendus = Array(retenus.prefix(n))
        retenus.removeFirst(rendus.count)
        for r in rendus { r.resume() }
    }

    func ouvrir() async -> Bool {
        allume = !coupe
        return allume
    }

    func fermer() { allume = false }

    func voir(_ sujet: Sujet) -> AsyncStream<Vus> {
        let vus = Vus(devant.count, reconnus: reconnus)
        return AsyncStream { sortie in
            sortie.yield(vus)
            sortie.finish()
        }
    }

    func prendre(_ sujet: Sujet) async -> [Cliche] { devant }

    func enchainer(_ sujet: Sujet) async -> Instantane? {
        guard let premier = devant.first else { return nil }
        let vus = ensemble ? devant : [premier], attend = lent
        devant.removeFirst(vus.count)
        return Instantane(apercu: premier, lecture: Task {
            if attend { await withCheckedContinuation { retenus.append($0) } }
            return vus
        })
    }

    func lire(_ fichiers: [Data], _ sujet: Sujet, origine: Papier.Origine) async -> [Cliche] { devant }
    func echantillon(_ sujet: Sujet, origine: Papier.Origine) -> [Cliche]? { nil }
    func image(_ sujet: Sujet, _ lumiere: Lumiere, cadre: CGRect) -> AnyView { AnyView(EmptyView()) }
}
