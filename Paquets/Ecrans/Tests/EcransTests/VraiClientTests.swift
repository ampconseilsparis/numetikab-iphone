@testable import Ecrans
import Foundation
import Noyau
import Testing
import UIKit

/// Chez un vrai client : ses vrais fichiers, son année, ce qu'il signe. Rien n'est annoncé qui ne soit fait.
@MainActor @Suite(.timeLimit(.minutes(2)))
struct VraiClientTests {
    private let source: SourceDEssai
    private let appareil = AppareilDEssai()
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
        let annee = try manque ?? Self.lire("annee.json", Manque.self), gestion = try Self.lire("argent.json", Gestion.self)
        let lune = try Contrat.lire(Societe.self, Data(societe.utf8))
        await source.accueillir(lune, annee, gestion)
        var services = Services.demonstration
        services.ecrire = { [notes] mail in
            notes.mails.append(mail)
            return notes.part
        }
        services.partager = { [notes] fichiers in
            notes.fichiers = fichiers
            notes.contenus = fichiers.compactMap { try? Data(contentsOf: $0) }
        }
        let e = Espace(source: source, appareil: appareil, services: services, reserve: Reserve(dossier: dossier), porte: .ouverte, horloge: { midi })
        e.delai = 0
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

    /// Des documents illisibles gardent ce qu'ils montraient, et ses papiers peuvent toujours partir. Un accès fermé, lui, efface tout.
    @Test func ceQuiNeSeLitPasNArreteRien() async throws {
        await source.brouiller(true)
        let e = try await ouvrir()
        #expect(e.etat == .pret && e.bilan != nil && e.documents == .aucun && e.gestion == nil)
        await source.brouiller(false)
        await e.charger()
        let lus = e.documents, gestion = e.gestion
        #expect(gestion != nil && !lus.documents.isEmpty && !e.messages.isEmpty)
        await source.brouiller(true)
        await e.charger()
        #expect(e.etat == .pret && e.documents == lus && e.gestion == gestion && !e.messages.isEmpty)
        await source.fermer()
        await e.charger()
        #expect(e.porte == .fermee && e.documents == .aucun && e.gestion == nil && e.bilan == nil && e.jeu.isEmpty)
    }

    /// Sa société vient d'être ouverte : la liste se prépare, puis elle arrive toute seule.
    @Test func laListeSePrepare() async throws {
        var m = Manque(societe: "boulangerie-lune", enPreparation: true)
        let e = try await ouvrir(m)
        e.baseGestion = nil
        e.recalculer()
        let prepare = Espace.EnTete(Textes.Accueil.bonjour(e.prenom), Textes.Accueil.jePrepare)
        #expect(e.enPreparation && e.jeu.isEmpty && !e.moisFini && e.enTete == prepare)
        // Il lui manque déjà un relevé : c'est lui qu'on demande.
        var mois = try #require(try Self.lire("manque.json", Manque.self).mois)
        mois.fournisseurs = mois.fournisseurs.filter { $0.nature == .releve }
        mois.question = nil
        m.mois = mois
        e.base = m
        e.recalculer()
        #expect(e.enTete.titre == Textes.Accueil.ilManque(mois.reste) && mois.reste > 0)
        // Il est arrivé, mais le mois n'est pas complet pour autant.
        for p in mois.fournisseurs.flatMap(\.paiements) { e.base.mois?.noter(.recu(papier: p.id), pour: p.id) }
        e.recalculer()
        #expect(e.enTete == prepare && !e.moisFini)
        // Ses achats sont lus : la phrase s'en va, et la carte du mois complet revient.
        e.base.enPreparation = nil
        e.recalculer()
        #expect(!e.enPreparation && e.moisFini && e.enTete.titre == Textes.Accueil.merci(e.prenom))
    }

    // MARK: L'année

    /// Rien ce mois-ci, mais l'année attend encore : il ne dit pas que c'est fini.
    @Test func rienCeMoisCiMaisLAnnee() async throws {
        var m = try Self.lire("annee.json", Manque.self)
        var mois = try #require(try Self.lire("manque.json", Manque.self).mois)
        (mois.fournisseurs, mois.question, mois.attendus, mois.prochainsReleves) = ([], nil, 0, 1)
        m.mois = mois
        let e = try await ouvrir(m)
        let b = try #require(e.bilan)
        #expect(e.mois?.vide == true && !b.fini && e.jeu.map { $0.id } == ["lettre-lettre-2027", "annee-2026"])
        #expect(e.enTete == Espace.EnTete(Textes.Accueil.toutEstLa, Textes.Accueil.resteAFaire(questions: 0, signatures: 1, autres: 1), .content))
        e.ouvrir(.annee, dans: .achats)
        #expect(e.parole == Paroles.bilan(b, collaborateur: e.collaborateur, aujourdhui: e.aujourdhui, seul: e.arriveSeul))
        // Sans année à finir ni lettre à signer, il n'a plus rien à faire.
        e.base.bilan = nil
        e.baseGestion = nil
        e.recalculer()
        #expect(e.jeu.isEmpty && e.enTete == Espace.EnTete(Textes.Accueil.merci(e.prenom), Textes.Accueil.plusRien, .content))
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
        e.ouvrir(.annee, dans: .achats)
        e.ouvrir(e.page(de: g))
        #expect(e.page == .fournisseur(g.clef))
        e.choisir(.fichiers, pour: .geste(g.id))
        #expect(e.selecteur == .fichiers)
        e.selecteur = nil
        appareil.devant = [Cliche(fichier: Data("une année".utf8), lecture: Lecture(nature: .facture), origine: .fichier)]
        await e.recevoirFichiers([Data("une année".utf8)], origine: .fichier)
        // Il retrouve la route de l'année, et l'appareil photo ne l'attend plus.
        #expect(e.lampe == nil && e.lecture == nil && e.page == .annee && e.prise.but == .papier(nil))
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

    /// « Envoyer seulement » ne voit ni l'année, ni ce qui se signe.
    @Test func envoyerSeulement() async throws {
        let e = try await ouvrir(droits: "factures")
        #expect(e.bilan == nil && e.jeu.isEmpty && e.manquent(.documents) == 0)
    }

    // MARK: Des centaines de factures

    /// Quatre cent six factures chez soixante et un fournisseurs : la pastille, la pochette et la liste disent le même nombre.
    @Test func desCentainesDeFactures() async throws {
        let e = try await ouvrir(try Self.lire("../scenario/beaucoup.json", Manque.self))
        let tous = e.parFournisseur, (ici, partis) = e.lignes(tous)
        #expect(e.manquent(.achats) == 406 && e.sansFacture == Montant(centimes: 20_767_462))
        #expect(tous.count == 61 && ici.count == 61 && partis.isEmpty)
        #expect(tous.reduce(0) { $0 + $1.manquent } == 406 && tous.reduce(Montant.zero) { $0 + $1.montant } == e.sansFacture)
        // Celles de décembre et celles d'avant sont ensemble, le plus gros en haut. Une seule facture garde sa ligne à elle.
        #expect(tous[0].nom == "Halles Moreau" && tous[0].manquent == 55 && zip(tous, tous.dropFirst()).allSatisfy { $0.montant >= $1.montant })
        #expect(Espace.gros(tous) == 3 && ici.count { if case .une = $0 { true } else { false } } == 27)
        // L'appareil photo, lui, ne parle que du mois demandé.
        #expect(e.mois?.reste == 28 && e.enTete == Espace.EnTete(Textes.Accueil.ilManque(28), Textes.Accueil.pour(12)))
    }

    /// Il en montre une, sans rien toucher avant : elle trouve sa place parmi les quatre cents. Puis toutes celles d'un fournisseur, d'un coup.
    @Test func ellesSeRangentToutesSeules() async throws {
        let e = try await ouvrir(try Self.lire("../scenario/beaucoup.json", Manque.self))
        func facture(_ a: Espace.Achat) -> Cliche {
            Cliche(fichier: Data(a.id.utf8), lecture: Lecture(nature: .facture, fournisseur: a.nom, jour: a.jour, montant: a.montant), origine: .fichier)
        }
        let une = try #require(e.achats.first { $0.chez == "boissons dorval" && $0.aEnvoyer })
        e.choisir(.fichiers, pour: .papier(nil))
        e.selecteur = nil
        appareil.devant = [facture(une)]
        await e.recevoirFichiers([Data("une".utf8)], origine: .fichier)
        let depose = await source.deposes.last
        #expect(depose?.paiement == une.id && e.manquent(.achats) == 405 && e.chez("boissons dorval")?.manquent == 54)

        let siennes = e.achats.filter { $0.chez == "halles moreau" && $0.aEnvoyer }
        e.ouvrir(chez: "halles moreau")
        e.choisir(.fichiers, pour: .papier(nil), chez: "halles moreau")
        e.selecteur = nil
        appareil.devant = siennes.map(facture)
        await e.recevoirFichiers([Data("toutes".utf8)], origine: .fichier)
        #expect(siennes.count == 55 && e.chez("halles moreau")?.manquent == 0 && e.manquent(.achats) == 350)
        // Plus rien chez lui : la liste revient, et le suivant est en haut.
        #expect(e.page == nil && e.lignes(e.parFournisseur).aEnvoyer.first?.id == "chez-boissons dorval")
    }

    /// « Carburant » n'est pas un fournisseur : rien à lui écrire. Chaque ligne dit sa station, et un ticket la retrouve par sa somme et son jour.
    @Test func leCarburantTicketParTicket() async throws {
        let e = try await ouvrir(try Self.lire("../scenario/beaucoup.json", Manque.self))
        let c = try #require(e.chez("carburant")), g = try #require(c.geste)
        #expect(g.unParUn && g.corps == nil && c.manquent == 36 && e.resume(c) == Textes.Pochettes.factures(36, .facture, nil))
        #expect(c.achats.allSatisfy { $0.moyen?.contains("chez") == true && !$0.ou.isEmpty } && Set(c.achats.map(\.moyen)).count == 3)
        #expect(Textes.Bilan.resume(g) == Typo.afficher("33 factures à photographier") && Textes.Factures.photos(c.manquent) == Textes.Factures.photo)
        let plein = try #require(c.achats.first { $0.aEnvoyer })
        e.ouvrir(chez: c.id)
        e.choisir(.fichiers, pour: .papier(nil), chez: c.id)
        e.selecteur = nil
        appareil.devant = [Cliche(fichier: Data("plein".utf8), lecture: Lecture(nature: .facture, fournisseur: "Station du Lac", jour: plein.jour, montant: plein.montant), origine: .fichier)]
        await e.recevoirFichiers([Data("plein".utf8)], origine: .fichier)
        #expect(await source.deposes.last?.paiement == plein.id && e.chez("carburant")?.manquent == 35)
        // Un chèque non plus ne dit pas à qui : seule, sa facture garde sa ligne.
        let cheque = try #require(e.parFournisseur.first { $0.nom.hasPrefix("Chèque") })
        #expect(cheque.geste?.unParUn == true && cheque.manquent == 1 && cheque.achats.first?.moyen == nil && cheque.achats.first?.ou.isEmpty == false)
    }

    // MARK: Le mois

    /// Fin décembre, le cabinet demande encore ceux de novembre : on parle de novembre, et le compte garde ceux qui sont arrivés.
    @Test func lesPapiersDUnMoisPlusAncien() async throws {
        var m = try Self.lire("manque.json", Manque.self)
        var mois = try #require(m.mois)
        for f in mois.fournisseurs.indices {
            for p in mois.fournisseurs[f].paiements.indices {
                mois.fournisseurs[f].paiements[p].jour = mois.fournisseurs[f].paiements[p].jour.flatMap { Jour(annee: 2026, mois: 11, jour: min($0.jour, 30)) }
            }
        }
        mois.noter(.recu(papier: "un"), pour: "primeurs-1")
        mois.noter(.explique(.dejaEnvoyee), pour: "four-1")
        m.mois = mois
        m.bilan = nil
        let e = try await ouvrir(m), tous = e.achatsAttendus
        #expect(e.mois?.moisDesPapiers == 11)
        #expect(tous.map(\.id) == ["primeurs-1", "primeurs-2", "froid-1", "four-1", "primeurs-3"])
        #expect(tous.count { $0.etat == .recu(papier: "un") } == 1 && e.manquent(.achats) == 3)
        #expect(e.jeu.first.map { MotsDeCarte($0, e).titre } == Textes.Envoi.duMois(.releve, 11))
    }

    /// Quand le cabinet redemande un papier, la carte dit pourquoi. Un document dit d'abord ce qu'on en attend.
    @Test func laCarteDitPourquoi() async throws {
        var m = try Self.lire("manque.json", Manque.self)
        let froid = try #require(m.mois?.fournisseurs.firstIndex { $0.id == "froid" })
        m.mois?.fournisseurs[froid].mot = "Il manque la page 2. Reprenez les trois."
        var kbis = try #require(m.mois?.fournisseurs.first { $0.id == "caisse" })
        (kbis.id, kbis.nom, kbis.nature, kbis.ou) = ("kbis", "Kbis", .document, "")
        (kbis.paiements[0].id, kbis.paiements[0].jour) = ("kbis", nil)
        m.mois?.fournisseurs.append(kbis)
        let e = try await ouvrir(m), mots = { (id: String) in e.jeu.first { $0.id == "papiers-" + id }.map { MotsDeCarte($0, e) } }
        #expect(mots("froid")?.mini == "Il manque la page 2" && mots("froid")?.sous.hasSuffix("\nIl manque la page 2. Reprenez les trois.") == true)
        #expect(mots("kbis")?.mini == Textes.Factures.demande(par: e.collaborateur) && mots("kbis")?.sous == mots("kbis")?.mini)
    }

    /// Deux mois de retard à la banque et à la caisse : une carte chacune, qui dit lesquels.
    @Test func plusieursMoisDeRetard() async throws {
        var m = try Self.lire("manque.json", Manque.self)
        for id in ["banque", "caisse"] {
            let f = try #require(m.mois?.fournisseurs.firstIndex { $0.id == id })
            var avant = try #require(m.mois?.fournisseurs[f].paiements.first)
            (avant.id, avant.jour) = (id + "-11", Jour(annee: 2026, mois: 11, jour: 30))
            m.mois?.fournisseurs[f].paiements.insert(avant, at: 0)
        }
        let e = try await ouvrir(m), mots = { (id: String) in e.jeu.first { $0.id == "papiers-" + id }.map { MotsDeCarte($0, e) } }
        #expect(mots("banque")?.titre == Typo.afficher("2 relevés de banque") && mots("banque")?.mini == "Banque des Lilas, novembre et décembre")
        #expect(mots("caisse")?.titre == Typo.afficher("2 tickets Z de la caisse") && mots("caisse")?.mini == "Novembre et décembre")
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
