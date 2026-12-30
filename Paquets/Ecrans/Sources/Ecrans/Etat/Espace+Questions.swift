import Foundation
import Noyau
import SwiftUI

/// Poser une question, montrer un courrier.
extension Espace {
    func demander(_ texte: String) async {
        let propre = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !propre.isEmpty, !attendReponse else { return }
        question = ""
        withAnimation(mouvement(.glisse)) {
            idees.removeAll { $0 == propre }
            messages.append(Message(id: "question-\(messages.count + 1)", auteur: .client, texte: propre))
            attendReponse = true
        }
        let reponse = try? await source.demander(propre)
        withAnimation(mouvement(.glisse)) {
            attendReponse = false
            if let reponse, !reponse.texte.isEmpty {
                messages.append(reponse)
            } else {
                // Le robot ne sait pas : la question part chez la personne qui suit le dossier.
                messages.append(Message(id: "attente-\(messages.count + 1)", auteur: .robot, texte: Textes.Questions.parti(collaborateur), source: Textes.Questions.ici))
            }
        }
        dire(reponse?.texte.isEmpty == false ? Paroles.trouveReponse : Paroles.repondra(collaborateur))
    }

    /// « Une question », depuis un papier ou un document.
    func demander(sur nom: String) {
        eteindre()
        withAnimation(mouvement(.glisse)) { onglet = .questions }
        question = Textes.Questions.aPropos(nom)
    }

    func recevoirCourrier(_ c: Cliche) async {
        do {
            let courrier = try await source.lireCourrier(c.fichier)
            let id = "courrier-\(messages.count + 1)"
            messages.append(Message(id: id, auteur: .client, texte: "", courrier: courrier))
            reussites += 1
            appareil.fermer()
            eclairer(.courrier(id))
        } catch {
            withAnimation(mouvement(.glisse)) { prise.etape = .refus(.illisible) }
        }
    }
}
