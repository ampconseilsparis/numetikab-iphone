import Foundation
import Noyau
import SwiftUI

/// Le vrai fichier d'un papier ou d'un document. Tant qu'il arrive, il n'y a rien.
enum Original: Hashable {
    case la(Data)
    /// Le réseau a coupé : on peut réessayer.
    case ratee
    /// Le cabinet n'a pas de fichier pour lui.
    case absent

    var fichier: Data? { if case .la(let f) = self { f } else { nil } }
    /// Celui qui se lit dans l'application.
    var lisible: Data? { fichier.flatMap { Format($0) == nil ? nil : $0 } }
}

/// Ce qu'est un fichier, d'après ses premiers octets : le cabinet ne l'écrit nulle part.
nonisolated enum Format: String {
    case pdf, jpg, png, heic

    init?(_ fichier: Data) {
        let debut = Data(fichier.prefix(1024))
        if debut.range(of: Data("%PDF-".utf8)) != nil {
            self = .pdf
        } else if debut.starts(with: [0xFF, 0xD8, 0xFF]) {
            self = .jpg
        } else if debut.starts(with: [0x89, 0x50, 0x4E, 0x47]) {
            self = .png
        } else if debut.dropFirst(4).starts(with: Data("ftyp".utf8)) {
            self = .heic
        } else {
            return nil
        }
    }
}

/// Lire et envoyer les originaux. Ils restent en mémoire le temps de la séance, et rien n'en reste une fois l'accès fermé.
extension Espace {
    /// Demandé au cabinet la première fois. Vide s'il n'est pas venu : `originaux` dit pourquoi.
    @discardableResult
    func ouvrir(original p: PieceRangee) async -> Data? {
        if let la = originaux[p]?.fichier { return la }
        let de = societe?.id
        originaux[p] = nil
        let venu: Original
        do {
            venu = try await .la(source.original(p))
        } catch is PasPris {
            venu = .absent
        } catch is AccesFerme {
            refermer()
            return nil
        } catch {
            // Il a refermé avant la fin : ce n'est pas une panne.
            guard !Task.isCancelled else { return nil }
            venu = .ratee
        }
        guard societe?.id == de else { return nil }
        originaux[p] = venu
        return venu.fichier
    }

    /// Les vrais fichiers, en une fois, avec des noms qui se lisent. S'il en manque un, rien ne part : il ne l'apprendrait que de celui qui les reçoit.
    func partager(_ pieces: [(nom: String, piece: PieceRangee)]) async {
        guard !occupe, !pieces.isEmpty else { return }
        occupe = true
        defer {
            occupe = false
            effacerPartage()
        }
        let de = societe?.id
        var fichiers: [(nom: String, contenu: Data)] = []
        for p in pieces {
            guard let contenu = await ouvrir(original: p.piece) else {
                guard societe?.id == de, porte == .ouverte else { return }
                return dire(originaux[p.piece] == .absent ? Paroles.sansOriginal : Paroles.originalFerme, pendant: 4.2)
            }
            fichiers.append((nom: p.nom, contenu: contenu))
        }
        guard societe?.id == de, porte == .ouverte else { return }
        do {
            let ou = try poser(fichiers)
            await services.partager(ou)
        } catch {
            dire(Paroles.originalFerme, pendant: 4.2)
        }
    }

    /// Chiffrés tant que l'iPhone est verrouillé, et effacés dès que la feuille de partage se referme.
    private func poser(_ fichiers: [(nom: String, contenu: Data)]) throws -> [URL] {
        try FileManager.default.createDirectory(at: dossierPartage, withIntermediateDirectories: true)
        var pris: Set<String> = [], ou: [URL] = []
        for f in fichiers {
            let nom = Self.nom(f.nom, f.contenu, sauf: pris), la = dossierPartage.appending(path: nom)
            pris.insert(nom.lowercased())
            try f.contenu.write(to: la, options: [.atomic, .completeFileProtection])
            ou.append(la)
        }
        return ou
    }

    /// « Bilan 2025.pdf ». Deux fichiers du même nom se suivent : « Bilan 2025 2.pdf ».
    static func nom(_ nom: String, _ contenu: Data, sauf pris: Set<String> = []) -> String {
        let interdits = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.newlines).union(.controlCharacters)
        let mots = nom.components(separatedBy: interdits).joined(separator: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        // Un nom qui commence par un point serait caché.
        let court = String(mots.drop { $0 == "." }.prefix(80)), propre = court.isEmpty ? Textes.Papiers.sansNom : court
        let fin = Format(contenu).map { "." + $0.rawValue } ?? ""
        var essai = propre + fin, n = 1
        while pris.contains(essai.lowercased()) {
            n += 1
            essai = propre + " " + String(n) + fin
        }
        return essai
    }

    private func effacerPartage() { try? FileManager.default.removeItem(at: dossierPartage) }

    func oublierOriginaux() {
        originaux = [:]
        effacerPartage()
    }
}
