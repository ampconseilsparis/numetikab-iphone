import Foundation
import Noyau
import SwiftUI

/// Poser une question, montrer un courrier.
extension Espace {
    /// Une question ne se garde pas : si elle ne part pas, elle revient sous ses doigts.
    func demander(_ texte: String) async {
        if question.hasSuffix("\n") { question.removeLast() }
        let propre = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !propre.isEmpty, !attendReponse else { return }
        guard reseau else { return dire(Paroles.pasParti) }

        let demandee = societe?.id, rang = idees.firstIndex(of: propre), id = UUID().uuidString.lowercased()
        question = ""
        withAnimation(mouvement(.glisse)) {
            if let rang { idees.remove(at: rang) }
            messages.append(Message(id: id, auteur: .client, texte: propre))
            attendReponse = true
        }
        let attente = try? await source.demander(propre, id: id)
        guard societe?.id == demandee else { return }
        withAnimation(mouvement(.glisse)) {
            attendReponse = false
            if let attente {
                // La réponse a pu arriver avant elle.
                if messages.last?.id == id { messages.append(attente) }
            } else {
                messages.removeAll { $0.id == id }
                if let rang { idees.insert(propre, at: min(rang, idees.count)) } else { question = question.isEmpty ? propre : propre + " " + question }
            }
        }
        dire(attente == nil ? Paroles.pasParti : Paroles.repondra(collaborateur))
    }

    /// La conversation, sans page par-dessus.
    func allerParler() {
        chemins[.cabinet] = nil
        aller(.pochette(.cabinet))
    }

    // MARK: La réponse

    /// La conversation telle que le cabinet la garde. La question qui part en ce moment n'y est pas encore : elle reste à l'écran.
    func poser(_ c: Conversation) {
        let part = attendReponse ? messages.last.flatMap { m in c.messages.contains { $0.id == m.id } ? nil : m } : nil
        messages = c.messages + (part.map { [$0] } ?? []) + demandes(sauf: c.messages)
        idees = c.idees.filter { $0 != part?.texte }
        nonLus = c.nonLus ?? 0
    }

    /// Le cabinet a répondu pendant qu'il est là : le robot le dit, où qu'il soit.
    func recevoir(_ c: Conversation) {
        let connus = Set(messages.map(\.id)), neuve = c.messages.contains { $0.auteur == .cabinet && !connus.contains($0.id) }
        withAnimation(mouvement(.glisse)) { poser(c) }
        guard neuve, porte == .ouverte, lampe == nil, let mot = Paroles.arrive(.reponse) else { return }
        reussites += 1
        dire(mot, pendant: 4.2)
    }

    /// La conversation est sous ses yeux, avec une réponse qu'il n'avait pas vue.
    var decouvre: Bool { nonLus > 0 && porte == .ouverte && vue == .pochette(.cabinet) && page == nil && lampe == nil && panneau == nil }

    /// Il l'a vue. Le cabinet le sait, et cesse de l'annoncer.
    func voirReponses() {
        guard decouvre, let derniere = messages.last(where: { $0.auteur == .cabinet }) else { return }
        nonLus = 0
        guard !fige else { return }
        Task { try? await source.lue(derniere.id) }
    }

    // MARK: Un papier à refaire

    private func phrase(_ p: PieceDuLot) -> String { p.demande ?? Textes.Demandes.phrase(p.nom) }

    /// Sa phrase toute faite part dans la conversation, même plus tard si le réseau manque. Il reste où il est.
    func demander(piece p: PieceDuLot) {
        guard !estDemandee(p) else { return }
        let m = Message(id: UUID().uuidString.lowercased(), auteur: .client, texte: phrase(p))
        withAnimation(mouvement(.glisse)) {
            messages.append(m)
            repondre(.message(id: m.id, texte: m.texte))
        }
        reussites += 1
        dire(Paroles.papierDemande(collaborateur))
    }

    /// Déjà demandée, et le cabinet n'a pas encore répondu.
    func estDemandee(_ p: PieceDuLot) -> Bool {
        let texte = phrase(p)
        guard let i = messages.lastIndex(where: { $0.auteur == .client && $0.texte == texte }) else { return false }
        return !messages[i...].contains { $0.auteur == .cabinet }
    }

    /// Celles qui attendent encore de partir : le cabinet ne les connaît pas.
    private func demandes(sauf connus: [Message]) -> [Message] {
        carnet.compactMap { r -> Message? in
            guard ici(r.societe), case .message(let id, let texte) = r.quoi, !connus.contains(where: { $0.id == id }) else { return nil }
            return Message(id: id, auteur: .client, texte: texte)
        }
    }

    // MARK: Un papier, un courrier

    /// « Une question », depuis un papier ou un document. Ce qu'il avait commencé à écrire reste, derrière.
    func demander(sur nom: String) {
        eteindre()
        allerParler()
        question = Textes.Questions.aPropos(nom) + (question.hasSuffix(": ") ? "" : question)
    }

    func recevoirCourrier(_ cliches: [Cliche]) async {
        let id = prise.id, parti = await envoyer(cliches.map { Piece($0, genre: .courrier) })
        guard estLa(id) else { return }
        prise.tenues = []
        garderPile()
        guard let premier = parti.recus.first else { return conclure(parti) }
        reussites += 1
        suivante(vite: true)
        eclairer(.courrier(premier.id))
    }
}
