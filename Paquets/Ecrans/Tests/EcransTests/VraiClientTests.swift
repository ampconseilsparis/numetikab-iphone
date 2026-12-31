@testable import Ecrans
import Foundation
import Noyau
import Testing
import UIKit

/// Chez un vrai client : ses vrais fichiers, son année, son argent. Rien n'est annoncé qui ne soit fait.
@MainActor @Suite(.timeLimit(.minutes(2)))
struct VraiClientTests {
    private let source: SourceDEssai
    private let notes = Envois()
    private let dossier = FileManager.default.temporaryDirectory.appending(path: "vrai-" + UUID().uuidString)

    init() throws { source = try SourceDEssai() }

    private static func lire<T: Decodable>(_ nom: String, _ type: T.Type) throws -> T {
        let ou = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../Exemples/contrat-v1/" + nom).standardizedFileURL
        let texte = try String(contentsOf: ou, encoding: .utf8).replacing("pizza-soleil", with: "boulangerie-lune")
        return try Contrat.lire(type, Data(texte.utf8))
    }

    private func ouvrir(adresse: String = "", droits: String = "tout", _ manque: Manque? = nil) async throws -> Espace {
        let societe = #"{"id": "boulangerie-lune", "nom": "Boulangerie Lune", "adresse_papiers": "\#(adresse)", "droits": "\#(droits)"}"#
        let annee = try manque ?? Self.lire("annee.json", Manque.self), argent = try Self.lire("argent.json", Gestion.self)
        let lune = try Contrat.lire(Societe.self, Data(societe.utf8))
        await source.accueillir(lune, annee, argent)
        var services = Services.demonstration
        services.ecrire = { [notes] mail in
            notes.mails.append(mail)
            return notes.part
        }
        services.partager = { [notes] fichiers in
            notes.fichiers = fichiers
            notes.contenus = fichiers.compactMap { try? Data(contentsOf: $0) }
        }
        let e = Espace(source: source, appareil: AppareilDEssai(), services: services, reserve: Reserve(dossier: dossier), porte: .ouverte, horloge: { midi })
        e.relireReserve()
        await e.charger()
        return e
    }

    private func attendre(_ fini: () -> Bool) async {
        while !fini(), !Task.isCancelled { try? await Task.sleep(for: .milliseconds(5)) }
    }

    private static func pdf() -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 280)).pdfData { $0.beginPage() }
    }

    /// Une rubrique illisible garde ce qu'elle montrait, et ses papiers peuvent toujours partir. Un accès fermé, lui, efface tout.
    @Test func uneRubriqueIllisibleNArreteRien() async throws {
        await source.brouiller(true)
        let e = try await ouvrir()
        #expect(e.etat == .pret && e.bilan != nil && e.documents == .aucun && e.rubriques == [.factures, .documents, .questions])
        await source.brouiller(false)
        await e.charger()
        let lus = e.documents
        #expect(e.rubriques.contains(.argent) && !lus.documents.isEmpty && !e.messages.isEmpty)
        await source.brouiller(true)
        await e.charger()
        #expect(e.etat == .pret && e.documents == lus && e.argent != nil && !e.messages.isEmpty)
        await source.fermer()
        await e.charger()
        #expect(e.porte == .fermee && e.documents == .aucun && e.argent == nil)
    }

    // MARK: L'année

    /// Rien ce mois-ci, mais l'année attend encore : il parle de l'année, il ne dit pas que rien ne presse.
    @Test func rienCeMoisCiMaisLAnnee() async throws {
        var m = try Self.lire("annee.json", Manque.self)
        var mois = try #require(try Self.lire("manque.json", Manque.self).mois)
        (mois.fournisseurs, mois.question, mois.attendus, mois.prochainsReleves) = ([], nil, 0, 1)
        m.mois = mois
        let e = try await ouvrir(m)
        let b = try #require(e.bilan)
        #expect(e.mois?.vide == true && !b.fini)
        #expect(e.parole == Paroles.bilan(b, collaborateur: e.collaborateur, aujourdhui: e.aujourdhui, seul: e.arriveSeul))
        // Sans année à finir, rien ne presse.
        e.base.bilan = nil
        e.recalculer()
        #expect(e.parole == Paroles.vide(e.prenom))
    }

    /// Son fichier est arrivé, mais personne ne l'a lu : aucun compte ne s'annonce, et il n'a plus rien à faire.
    @Test func unFichierArriveSansEtreLu() async throws {
        var m = try Self.lire("annee.json", Manque.self)
        let recu = try Self.lire("fichier-recu.json", FichierLu.self)
        m.bilan?.gestes[0].etat = nil
        m.bilan?.gestes[0].recus = nil
        let e = try await ouvrir(m)
        await source.lire(recu)
        let g = try #require(e.bilan?.gestes.first)
        e.ouvrir(.annee)
        e.ouvrir(.geste(g.id))
        await e.lireFichier(g, [Cliche(fichier: Data("une année".utf8), lecture: Lecture(nature: .facture), origine: .fichier)])
        #expect(e.lampe == nil && e.lecture == nil && e.page == .annee)
        #expect(e.geste(g.id)?.etat == .lecture && e.geste(g.id)?.recus == nil && e.parole == Paroles.fichierArrive)
        // Plus tard, toutes ses factures sont rangées.
        let avant = e.bilan
        e.base.bilan?.noter(.recu, pour: g.id)
        e.recalculer()
        e.annoncer(depuis: avant)
        #expect(e.parole == Paroles.toutRange(g))
    }

    /// L'adresse du fournisseur est déjà dans le mail. Celle où répondre ne s'écrit que si la société en a une.
    @Test func leMailToutPret() async throws {
        let e = try await ouvrir()
        let g = try #require(e.geste("2026-primeurs-lacroix")), froid = try #require(e.geste("2026-froid-express"))
        #expect(e.courriel(g).a == "factures@exemple.fr" && !e.courriel(g).corps.contains(Textes.Bilan.repondreA))
        #expect(e.courriel(froid).a == "Froid Express")
        await e.ecrire(froid)
        #expect(e.geste(froid.id)?.etat == .demande && e.parole == Paroles.demande(seul: false))
        // Il l'a refermé sans l'envoyer : le geste revient.
        e.seRaviser(froid)
        #expect(e.geste(froid.id)?.etat == nil)
        let suivie = try await ouvrir(adresse: "lune@exemple.fr")
        #expect(suivie.courriel(g).corps.contains("lune@exemple.fr"))
    }

    /// « Envoyer seulement » ne voit ni l'année, ni l'argent.
    @Test func envoyerSeulement() async throws {
        let e = try await ouvrir(droits: "factures")
        #expect(e.bilan == nil && e.rubriques == [.factures, .documents, .questions])
    }

    // MARK: Les vrais fichiers

    @Test func lOriginalSOuvre() async throws {
        let pdf = Self.pdf(), kbis = PieceRangee.document("kbis")
        await source.garder([kbis: pdf])
        let e = try await ouvrir()
        e.eclairer(.document("kbis"))
        #expect(e.parole == Paroles.ouvreOriginal)
        await source.couper(true)
        await e.ouvrir(original: kbis)
        #expect(e.originaux[kbis] == .ratee && e.parole == Paroles.originalFerme)
        await source.couper(false)
        await e.ouvrir(original: kbis)
        #expect(e.originaux[kbis]?.lisible == pdf && e.parole != Paroles.originalFerme)
        // Gardé le temps de la séance : il se rouvre sans réseau.
        await source.couper(true)
        let encore = await e.ouvrir(original: kbis), ouverts = await source.ouverts
        #expect(encore == pdf && ouverts == [kbis])
        await source.couper(false)
        await e.ouvrir(original: .papier("inconnu"))
        #expect(e.originaux[.papier("inconnu")] == .absent)
        e.vider()
        #expect(e.originaux.isEmpty)
    }

    /// Une photo se lit comme une page. Ce qui ne se lit pas ici ne s'ouvre pas.
    @Test func cesFichiersSeLisent() {
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 20)).jpegData(withCompressionQuality: 0.8) { $0.fill(CGRect(x: 0, y: 0, width: 40, height: 20)) }
        #expect(LecteurPages.document(photo)?.pageCount == 1 && LecteurPages.document(Self.pdf())?.pageCount == 1)
        #expect(Format(photo) == .jpg && Format(Self.pdf()) == .pdf && Format(Data("bonjour".utf8)) == nil)
        #expect(Original.la(Data("bonjour".utf8)).lisible == nil)
    }

    /// Les vrais fichiers partent ensemble, bien nommés, et rien n'en reste sur l'iPhone.
    @Test func partagerLesVraisFichiers() async throws {
        let pdf = Self.pdf(), kbis = PieceRangee.document("kbis"), rib = PieceRangee.document("rib")
        await source.garder([kbis: pdf, rib: Data("bonjour".utf8)])
        let e = try await ouvrir()
        await e.partager([(nom: "Bilan / 2025", piece: kbis), (nom: "Bilan : 2025", piece: kbis), (nom: "", piece: rib)])
        #expect(notes.fichiers.map(\.lastPathComponent) == ["Bilan 2025.pdf", "Bilan 2025 2.pdf", Textes.Papiers.sansNom])
        #expect(notes.contenus == [pdf, pdf, Data("bonjour".utf8)])
        let restent = notes.fichiers.filter { FileManager.default.fileExists(atPath: $0.path()) }
        #expect(restent.isEmpty && !e.occupe)
        // Il en manque un : rien ne part.
        notes.fichiers = []
        await e.partager([(nom: "Kbis", piece: kbis), (nom: "Statuts", piece: .document("statuts"))])
        #expect(notes.fichiers.isEmpty && e.parole == Paroles.sansOriginal)
    }

    /// Un papier trop ancien se demande d'un geste, même sans réseau, et une seule fois.
    @Test func demanderUnPapier() async throws {
        let e = try await ouvrir()
        e.reseau = false
        await source.couper(true)
        let p = try #require(e.lot("banque")?.pieces.first { $0.etat == .aDemander }), phrase = try #require(p.demande)
        #expect(!e.estDemandee(p))
        e.demander(piece: p)
        e.demander(piece: p)
        #expect(e.estDemandee(p) && e.messages.count { $0.texte == phrase } == 1 && e.carnet.count == 1)
        #expect(e.parole == Paroles.papierDemande(e.collaborateur))
        // L'application se ferme, puis le réseau revient.
        await source.couper(false)
        let apres = try await ouvrir()
        #expect(apres.estDemandee(p))
        await apres.rattraper()
        await attendre { apres.carnet.isEmpty }
        let reponses = await source.reponses
        #expect(reponses.count == 1 && apres.estDemandee(p))
        // Le cabinet a répondu : elle peut se redemander.
        apres.recevoir(Conversation(messages: apres.messages + [Message(id: "r", auteur: .cabinet, texte: "Le voilà.")]))
        #expect(!apres.estDemandee(p))
        // Il n'en veut pas : la phrase s'en va, et le robot le dit.
        await source.nePrendRien()
        apres.demander(piece: p)
        #expect(apres.estDemandee(p))
        await attendre { apres.carnet.isEmpty }
        #expect(!apres.estDemandee(p) && apres.parole == Paroles.pasPris(apres.collaborateur))
    }

    // MARK: L'argent

    /// Le cabinet propose un taux ; celui qu'il choisit passe devant, le temps de sa facture.
    @Test func leTauxPropose() async throws {
        let e = try await ouvrir()
        #expect(e.argent?.taux == 100 && e.tauxFacture == 100)
        e.tauxFacture = 55
        #expect(e.facture.taux == 55 && e.tauxFacture == 55)
        e.facture = BrouillonFacture()
        #expect(e.tauxFacture == 100)
        // Rien de proposé, ou un taux qu'on ne sait pas montrer : le taux normal.
        for inconnu in [nil, 21] as [Int?] {
            e.gestion?.argent?.taux = inconnu
            #expect(e.tauxFacture == 200)
        }
    }

    /// C'est lui qui envoie le mail. S'il y renonce, personne n'est relancé.
    @Test func relancerUnClient() async throws {
        let e = try await ouvrir()
        let studio = try #require(e.argent?.aEncaisser.last), mairie = try #require(e.argent?.aEncaisser.first)
        notes.part = false
        await e.relancer(studio)
        #expect(e.argent?.aEncaisser.last?.relance == nil && e.carnet.isEmpty)
        notes.part = true
        await e.relancer(studio)
        #expect(e.argent?.aEncaisser.last?.relance == true && e.parole == Paroles.relance("Studio Mirabelle"))
        await e.relancer(mairie)
        #expect(notes.mails.map(\.a) == ["Studio Mirabelle", "Studio Mirabelle", "comptabilite@exemple.fr"])
    }

    /// Un client dont personne n'a l'adresse : on la lui demande, sans l'y obliger.
    @Test func facturerUnClientSansAdresse() async throws {
        let e = try await ouvrir()
        e.facture.objet = "Goûter"
        e.facture.montant = Montant(euros: 90)
        e.facture.client = "Mairie de Valbourg"
        #expect(!e.clientSansMail && e.facturePrete?.client.mail == "comptabilite@exemple.fr")
        e.facture.client = "École des Tilleuls"
        #expect(e.clientSansMail && e.facturePrete != nil)
        e.facture.mail = "ecole@"
        #expect(e.mailIncomplet && e.facturePrete == nil)
        e.facture.mail = "ecole@exemple.fr"
        #expect(e.facturePrete?.client == Client(nom: "École des Tilleuls", mail: "ecole@exemple.fr"))
        // Repassé à un client connu, ce qu'il a tapé pour l'autre ne sert plus.
        e.facture.client = "Mairie de Valbourg"
        #expect(e.facturePrete?.client.mail == "comptabilite@exemple.fr" && !e.mailIncomplet)
    }

    /// Le cabinet ne connaît pas la distance : il l'écrit.
    @Test func sesKilometres() async throws {
        let e = try await ouvrir()
        #expect(e.kilometres == nil)
        e.ajouterTrajets()
        #expect(e.argent?.avances.count == 1)
        e.avance.kilometres = "1 20"
        e.ajouterTrajets()
        #expect(e.argent?.avances.last?.kilometres == 120 && e.argent?.avances.last?.montant == Montant(centimes: 7_632))
        #expect(e.avance.kilometres.isEmpty)
    }
}

private let midi = Moment(jour: Jour(annee: 2027, mois: 1, jour: 13)!, heure: 14, minute: 2)

/// Ce qui est sorti de l'application.
@MainActor private final class Envois {
    var mails: [Courriel] = []
    /// Le mail est vraiment parti.
    var part = true
    var fichiers: [URL] = []
    var contenus: [Data] = []
}
