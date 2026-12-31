import Foundation
import Testing
@testable import Noyau

/// Les messages : au plus un par jour, jamais la nuit, et rien qui se lise par-dessus l'épaule.
struct AvisTests {
    /// Le mercredi 13 janvier 2027, à 14 h 02.
    private let midi = Moment(jour: Jour(annee: 2027, mois: 1, jour: 13)!, heure: 14, minute: 2)
    private func moment(_ annee: Int, _ mois: Int, _ jour: Int, _ heure: Int) -> Moment { Moment(jour: Jour(annee: annee, mois: mois, jour: jour)!, heure: heure, minute: 0) }
    private func net(_ s: String) -> String { s.replacing("\u{a0}", with: " ") }
    private func demande() throws -> Demande { try #require(try Exemples.mois().demande) }

    @Test func lesJoursDeLaSemaine() {
        #expect(midi.jour.jourDeSemaine == 3)
        #expect(Jour(annee: 2027, mois: 1, jour: 18)!.jourDeSemaine == 1)
        #expect(Jour(annee: 2027, mois: 1, jour: 17)!.jourDeSemaine == 7)
        #expect(Jour(annee: 2027, mois: 2, jour: 28)!.lendemain == Jour(annee: 2027, mois: 3, jour: 1))
        #expect(Jour(annee: 2028, mois: 2, jour: 28)!.lendemain == Jour(annee: 2028, mois: 2, jour: 29))
        #expect(Jour(annee: 2026, mois: 12, jour: 31)!.lendemain == Jour(annee: 2027, mois: 1, jour: 1))
    }

    @Test func leProchainRappel() {
        #expect(Rappel.lundi.prochain(apres: midi) == moment(2027, 1, 18, 15))
        #expect(Rappel.dimanche.prochain(apres: midi) == moment(2027, 1, 17, 20))
        #expect(Rappel.mensuel.prochain(apres: midi) == moment(2027, 2, 5, 15))
        #expect(Rappel.jamais.prochain(apres: midi) == nil)
        // À l'heure pile, c'est déjà le suivant.
        #expect(Rappel.lundi.prochain(apres: moment(2027, 1, 18, 14)) == moment(2027, 1, 18, 15))
        #expect(Rappel.lundi.prochain(apres: moment(2027, 1, 18, 15)) == moment(2027, 1, 25, 15))
        #expect(Rappel.mensuel.prochain(apres: moment(2027, 1, 5, 15)) == moment(2027, 2, 5, 15))
    }

    /// La demande du mois prend la place d'un rappel : elle n'en fait jamais un de plus.
    @Test func lesDeuxProchains() throws {
        let d = try demande()
        #expect(d.mois == 1 && d.releves == 1 && d.caisses == 1)
        let dit = { (r: Rappel, n: Int) in Programme(rappel: r, manquent: n, demande: d).prevus(apres: midi).map { "\($0.avis.sorte.rawValue) \($0.quand.jour.jour)/\($0.quand.jour.mois)" } }
        #expect(dit(.lundi, 7) == ["manque 18/1", "mois 8/2"])
        #expect(dit(.dimanche, 7) == ["manque 17/1", "mois 7/2"])
        #expect(dit(.mensuel, 7) == ["mois 5/2"])
        // Tout est là : seulement le mois suivant.
        #expect(dit(.lundi, 0) == ["mois 8/2"])
        #expect(dit(.jamais, 7).isEmpty)
    }

    @Test func rienDePlusQuandLeCabinetEcrit() throws {
        let p = Programme(rappel: .lundi, manquent: 7, demande: try demande(), cabinet: true)
        #expect(p.prevus(apres: midi).isEmpty && p.pastille == 7)
        #expect(Programme(rappel: .jamais, manquent: 7).pastille == 0)
    }

    /// La veille de sa TVA, au matin. Elle passe devant le rappel du même jour, et elle dit aussi ce qui manque.
    @Test func laVeilleDeLaTva() throws {
        let le25 = Jour(annee: 2027, mois: 1, jour: 25)!, p = Programme(rappel: .lundi, manquent: 3, demande: try demande(), tva: le25)
        let l = p.prevus(apres: midi)
        #expect(l.map(\.avis.sorte) == [.manque, .mois, .tva] && l.last?.quand == moment(2027, 1, 24, 10))
        let dimanche = Programme(rappel: .dimanche, manquent: 3, tva: le25).prevus(apres: moment(2027, 1, 18, 9))
        #expect(dimanche.map(\.avis.sorte) == [.tva])
        #expect(dimanche.map { net($0.texte) } == ["Le montant est dans l’application. Il manque aussi 3 papiers."])
        let seule = Programme(rappel: .lundi, manquent: 0, tva: le25)
        #expect(seule.prevus(apres: midi).map { net($0.texte) } == ["Le montant est dans l’application."])
        // La veille est passée, ou il ne veut aucun message.
        #expect(seule.prevus(apres: moment(2027, 1, 24, 10)).isEmpty)
        #expect(Programme(rappel: .jamais, manquent: 3, tva: le25).prevus(apres: midi).isEmpty)
        #expect(Jour(annee: 2027, mois: 1, jour: 1)!.veille == Jour(annee: 2026, mois: 12, jour: 31) && Jour(annee: 2028, mois: 3, jour: 1)!.veille == Jour(annee: 2028, mois: 2, jour: 29))
    }

    /// Tout est arrivé : la liste est vide, et c'est le cabinet qui dit combien il en demandera.
    @Test func leMoisSuivantSansListe() throws {
        var m = try Exemples.mois()
        m.fournisseurs = []
        #expect(m.demande == nil)
        (m.prochainsReleves, m.prochainesCaisses) = (2, 0)
        #expect(m.demande.map { [$0.releves, $0.caisses, $0.mois] } == [2, 0, 1])
        #expect(Programme(rappel: .lundi, manquent: 0, demande: m.demande).prevus(apres: midi).map(\.quand) == [moment(2027, 2, 8, 15)])
    }

    /// Ni banque ni caisse à suivre : aucun mois à demander.
    @Test func sansReleveNiCaisse() throws {
        var m = try Exemples.mois()
        m.fournisseurs.removeAll(where: \.nature.duMois)
        #expect(m.demande == nil)
        #expect(Programme(rappel: .lundi, manquent: 0, demande: m.demande).prevus(apres: midi).isEmpty)
    }

    /// « Me le redire demain » : promis tant qu'il manque quelque chose, et pas deux fois le même jour.
    @Test func redireDemain() {
        let p = Programme(rappel: .lundi, manquent: 3), demain = moment(2027, 1, 14, 15)
        let redit = p.redit(demain, apres: midi)
        #expect(redit?.quand == demain && redit.map { net($0.titre) } == "Il manque 3 papiers")
        #expect(p.redit(nil, apres: midi) == nil && p.redit(demain, apres: moment(2027, 1, 14, 16)) == nil)
        #expect(p.redit(moment(2027, 1, 18, 15), apres: midi) == nil)
        #expect(Programme(rappel: .lundi, manquent: 0).redit(demain, apres: midi) == nil)
        #expect(Programme(rappel: .jamais, manquent: 3).redit(demain, apres: midi) == nil)
        // Le cabinet écrit à cet iPhone, mais il ne sait pas ce qui a été promis ici.
        #expect(Programme(rappel: .lundi, manquent: 3, cabinet: true).redit(demain, apres: midi) != nil)
    }

    @Test func leMoisQuiFinit() throws {
        var d = try demande()
        let dit = { (d: Demande?) in
            let n = Textes.Notification.ecrire(.mois, d)
            return net(n.titre + " | " + n.sous)
        }
        #expect(dit(d) == "Janvier est terminé | Il me faut le relevé de la banque et le ticket Z de la caisse.")
        d.caisses = 0
        d.releves = 2
        #expect(dit(d) == "Janvier est terminé | Il me faut les relevés de vos 2 banques.")
        d.le = Jour(annee: 2027, mois: 1, jour: 5)!
        d.releves = 0
        d.caisses = 2
        #expect(dit(d) == "Décembre est terminé | Il me faut les tickets Z de vos 2 caisses.")
        #expect(net(Textes.Notification.ecrire(.manque, manquent: 1).titre) == "Il manque un papier")
    }

    // MARK: Ce que le cabinet envoie

    private struct Message: Decodable {
        struct Aps: Decodable {
            struct Alerte: Decodable { var title: String, body: String }
            var alert: Alerte
            var category: String
            var badge: Int?
        }
        var aps: Aps
        var avis: Avis
    }

    /// Le cabinet et l'iPhone écrivent les mêmes phrases.
    @Test func leCabinetDitLaMemeChose() throws {
        let m = try Exemples.lire("contrat-v1/avis.json", [String: Message].self), d = try demande()
        #expect(Set(m.keys) == Set(Avis.Sorte.allCases.map(\.rawValue)))
        for (nom, message) in m {
            let s = message.avis.sorte, dit = Textes.Notification.ecrire(s, manquent: 7, d)
            #expect(s.rawValue == nom && message.aps.category == nom)
            #expect(message.aps.alert.title == net(dit.titre) && message.aps.alert.body == net(dit.sous))
        }
        #expect(m["reprendre"]?.avis.paiement == "froid-1")
    }

    /// Un écran verrouillé se lit par-dessus l'épaule : ni nom, ni montant.
    @Test func niNomNiMontant() throws {
        let m = try Exemples.mois(), a = try Exemples.lire("contrat-v1/accueil.json", Accueil.self)
        let noms = m.fournisseurs.map(\.nom).filter { $0 != "Votre caisse" } + a.societes.map(\.nom) + [a.cabinet.nom, a.cabinet.collaborateur, a.personne.prenom]
        for s in Avis.Sorte.allCases {
            let n = Textes.Notification.ecrire(s, manquent: 7, m.demande), texte = n.titre + " " + n.sous
            #expect(!texte.contains("€") && !noms.contains { texte.contains($0) }, "\(s)")
        }
    }
}
