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

        let demandee = societe?.id, rang = idees.firstIndex(of: propre), id = UUID().uuidString
        question = ""
        withAnimation(mouvement(.glisse)) {
            if let rang { idees.remove(at: rang) }
            messages.append(Message(id: id, auteur: .client, texte: propre))
            attendReponse = true
        }
        let reponse = try? await source.demander(propre)
        guard societe?.id == demandee else { return }
        withAnimation(mouvement(.glisse)) {
            attendReponse = false
            if let reponse {
                messages.append(reponse)
            } else {
                messages.removeAll { $0.id == id }
                if let rang { idees.insert(propre, at: min(rang, idees.count)) } else { question = question.isEmpty ? propre : propre + " " + question }
            }
        }
        guard let reponse else { return dire(Paroles.pasParti) }
        // Sans texte : le robot ne sait pas, la question est chez la personne qui suit le dossier.
        dire(reponse.texte.isEmpty ? Paroles.repondra(collaborateur) : Paroles.trouveReponse)
    }

    /// « Une question », depuis un papier ou un document. Ce qu'il avait commencé à écrire reste, derrière.
    func demander(sur nom: String) {
        eteindre()
        withAnimation(mouvement(.glisse)) { onglet = .questions }
        question = Textes.Questions.aPropos(nom) + (question.hasSuffix(": ") ? "" : question)
    }

    func recevoirCourrier(_ cliches: [Cliche]) async {
        let id = prise.id, parti = await envoyer(cliches.map { Piece($0, genre: .courrier) })
        guard estLa(id) else { return }
        guard let premier = parti.recus.first else { return conclure(parti) }
        if quitter != nil { return passer(.bonne(cliches[0].lecture), reussi: true) }
        reussites += 1
        appareil.fermer()
        eclairer(.courrier(premier.id))
    }
}
