import Demonstration
@testable import Ecrans
import Foundation
import Noyau
import Observation
import PDFKit
import Testing
import UIKit

private typealias T = Textes.Accueil
private typealias EnTete = Espace.EnTete

/// Les gestes du client, sans écran : ce qu'il donne n'est jamais perdu, et rien ne s'annonce trop tôt.
@MainActor @Suite(.timeLimit(.minutes(2)))
struct GestesTests {
    private let source: SourceDEssai
    private let appareil = AppareilDEssai()
    private let notes = Notes()
    private let dossier = FileManager.default.temporaryDirectory.appending(path: "gestes-" + UUID().uuidString)

    init() throws { source = try SourceDEssai() }

    /// L'application s'ouvre. Deux ouvertures de suite partagent ce qui est gardé sur l'iPhone.
    /// `delai` : combien de temps un papier reste rattrapable. Zéro, il part tout de suite.
    private func ouvrir(_ porte: Porte = .ouverte, delai: Double = 0) async -> Espace {
        var services = Services.demonstration
        services.rappeler = { [notes] p, choisi in notes.rappels.append("\(p.rappel) \(p.manquent) \(choisi)") }
        services.permis = { [notes] in notes.permis }
        services.ouvrir = { [notes] in notes.pages.append($0) }
        services.finir = { travail in Task { await travail() } }
        let e = Espace(source: source, appareil: appareil, services: services, reserve: Reserve(dossier: dossier), porte: porte, horloge: { midi })
        e.delai = delai
        e.relireReserve()
        await e.charger()
        e.veiller()
        return e
    }

    /// La facture de ce paiement, telle que l'iPhone la lirait.
    private func facture(_ paiement: Paiement.ID, _ e: Espace) throws -> Cliche {
        let (f, p) = try #require(e.fournisseur(de: paiement))
        return Cliche(fichier: Data(paiement.utf8), lecture: Lecture(nature: f.nature, fournisseur: f.nom, jour: p.jour, montant: p.montant))
    }

    /// La même, avec un montant qui ne va avec aucun paiement.
    private func douteuse(_ paiement: Paiement.ID, _ e: Espace) throws -> Cliche {
        var c = try facture(paiement, e)
        c.lecture.montant = Montant(centimes: 99_999)
        return c
    }

    /// Une vraie photo, pour les papiers de plusieurs pages.
    private func image(_ n: Int) -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 60, height: 85)).jpegData(withCompressionQuality: 0.8) { dessin in
            UIColor(white: 1 - CGFloat(n) / 10, alpha: 1).setFill()
            dessin.fill(CGRect(x: 0, y: 0, width: 60, height: 85))
        }
    }

    /// Une page d'une facture de trois. Son total n'est que sur la dernière.
    private func page(_ n: Int, sur: Int = 3) -> Cliche {
        let lignes = n == 1 ? ["Froid Express", "Facture du 12 décembre 2026", "Page 1 sur \(sur)"] : ["Page \(n) sur \(sur)"] + (n == sur ? ["Total TTC 284,17 €"] : [])
        return Cliche(fichier: image(n), lecture: Lecture(lignes: lignes, connus: ["Froid Express"]), lignes: lignes)
    }

    /// Le ticket Z d'un soir de décembre. Il porte le nom du client, jamais celui de la caisse.
    private func soir(_ jour: Int) -> Cliche {
        Cliche(fichier: Data("soir \(jour)".utf8), lecture: Lecture(
            nature: .ticketZ, fournisseur: "Pizza Soleil", jour: Jour(annee: 2026, mois: 12, jour: jour), montant: Montant(centimes: 120_000 + jour)
        ))
    }

    private func releve(_ mois: Int) -> Cliche {
        Cliche(fichier: Data("relevé \(mois)".utf8), lecture: Lecture(
            nature: .releve, fournisseur: "Banque des Lilas", debut: Jour(annee: 2026, mois: mois, jour: 1), jour: Jour.fin(duMois: mois, 2026)
        ))
    }

    /// Il les montre l'un après l'autre à l'appareil photo.
    private func prendre(_ photos: [Cliche], _ e: Espace) async {
        appareil.devant = photos
        for _ in photos { await e.declencher() }
        await ranger(e)
    }

    /// Posés côte à côte : une seule photo.
    private func prendreEnsemble(_ papiers: [Cliche], _ e: Espace) async {
        appareil.ensemble = true
        appareil.devant = papiers
        await e.declencher()
        await ranger(e)
        appareil.ensemble = false
    }

    /// Tout est lu, et chaque papier complet est rangé.
    private func ranger(_ e: Espace) async {
        await attendre { e.lectures.isEmpty && !e.trie }
        await e.avancer()
        await attendre { !e.trie }
    }

    private func cEstTout(_ e: Espace) async {
        e.terminer()
        await ranger(e)
    }

    /// Le fichier qu'il vient de choisir dans son iPhone.
    private func choisir(_ papiers: [Cliche], _ e: Espace) async {
        appareil.devant = papiers
        e.selecteur = nil
        await e.recevoirFichiers(papiers.map { _ in Data("choisi".utf8) }, origine: .fichier)
    }

    /// Le temps pour changer d'avis est passé.
    private func laisserPartir(_ e: Espace) async {
        e.file.reprendre()
        await e.rattraper()
    }

    private func attendre(_ fini: () -> Bool) async {
        while !fini(), !Task.isCancelled { try? await Task.sleep(for: .milliseconds(2)) }
    }

    /// Les paiements des papiers arrivés au cabinet, dans l'ordre.
    private func arrives() async -> [Paiement.ID?] { await source.deposes.map(\.paiement) }

    private func cartes(_ e: Espace) -> [AFaire.ID] { e.jeu.map { $0.id } }
    private func carte(_ id: AFaire.ID, _ e: Espace) throws -> AFaire { try #require(e.jeu.first { $0.id == id }) }

    /// Le cabinet a tout reçu, sauf ce qu'il demande en plus.
    private func toutRecevoir(_ e: Espace) {
        for p in e.mois?.fournisseurs.flatMap(\.paiements) ?? [] { e.base.mois?.noter(.recu(papier: "recu-" + p.id), pour: p.id) }
        e.recalculer()
    }

    // MARK: Un papier part tout seul

    @Test func unPapierCompletPartToutSeulEtPeutRevenir() async throws {
        let e = await ouvrir(delai: 60)
        await prendre([try facture("froid-1", e)], e)
        let avant = await arrives()
        #expect(avant.isEmpty && e.partance?.ou == .achats && e.envol?.ou == .achats && e.rattrapable)
        #expect(e.mois?.reste == 6 && e.mois?.enRoute == 1 && e.prise.pile.isEmpty && e.prise.ouverte)

        // « Annuler » : sa ligne est de nouveau à envoyer.
        e.annulerDepart()
        #expect(e.partance == nil && e.envol == nil && e.parole == Paroles.efface)
        #expect(e.mois?.reste == 7 && e.mois?.enRoute == 0 && e.file.enAttente == 0 && gardes.isEmpty)
        #expect(e.achats.first { $0.id == "froid-1" }?.aEnvoyer == true)
        await laisserPartir(e)
        let apres = await arrives()
        #expect(apres.isEmpty)
        // Il le montre de nouveau : il part comme si de rien n'était.
        await prendre([try facture("froid-1", e)], e)
        #expect(e.rattrapable && e.partance?.deja == false && e.mois?.reste == 6)
    }

    @Test func passeLeDelaiIlEstParti() async throws {
        let e = await ouvrir(delai: 0.2)
        await prendre([try facture("froid-1", e)], e)
        await attendre { e.file.enAttente == 0 }
        let deposes = await arrives()
        #expect(deposes == ["froid-1"] && !e.rattrapable)
        // « Annuler » et « Page 2 » ne font plus rien.
        e.annulerDepart()
        e.ajouterPage()
        #expect(e.mois?.reste == 6 && e.mois?.recus == 30 && e.prise.pile.isEmpty)
    }

    /// Il quitte l'application : ce qui attendait encore un instant part tout de suite.
    @Test func sortirFaitPartir() async throws {
        let e = await ouvrir(delai: 60)
        await prendre([try facture("froid-1", e)], e)
        e.sortir()
        #expect(e.partance == nil && !e.rattrapable)
        await attendre { e.file.enAttente == 0 }
        let deposes = await arrives()
        #expect(deposes == ["froid-1"] && gardes.isEmpty)
    }

    /// Chaque papier a sa pastille : « Annuler » ne reprend que le dernier.
    @Test func annulerNeRameneQueLeDernier() async throws {
        let e = await ouvrir(delai: 60)
        await prendre([try facture("froid-1", e), try facture("four-1", e)], e)
        #expect(e.mois?.reste == 5)
        e.annulerDepart()
        #expect(e.mois?.reste == 6)
        await laisserPartir(e)
        let deposes = await arrives()
        #expect(deposes == ["froid-1"])
    }

    /// Rien n'est écrit sur la feuille : il touche « Page 2 », et la photo suivante complète le papier.
    @Test func ilDitQueCEstLaPageDeux() async throws {
        let e = await ouvrir(delai: 60)
        var recto = try facture("froid-1", e)
        recto.fichier = image(1)
        await prendre([recto], e)
        e.ajouterPage()
        #expect(e.partance == nil && e.mois?.reste == 7 && e.prise.pile.count == 1 && e.laSuite && e.attendSuite)
        #expect(e.enTete == EnTete(T.page(2, sur: nil), T.suiteOuFini, .yeux(.bas)))
        await prendre([Cliche(fichier: image(2), lecture: Lecture(nature: .facture))], e)
        #expect(e.partance?.photos.count == 2 && e.prise.pile.isEmpty && e.mois?.reste == 6)
        await laisserPartir(e)
        let deposes = await source.deposes, seul = try #require(deposes.first)
        #expect(deposes.count == 1 && seul.paiement == "froid-1" && PDFDocument(data: seul.fichier)?.pageCount == 2)
    }

    // MARK: Ce que l'appareil prend tout seul

    @Test func laPhotoPartTouteSeuleUneSeuleFois() async throws {
        let e = await ouvrir()
        let page = try facture("froid-1", e)
        appareil.seul = true
        appareil.devant = [page, page]
        e.photographier(.papier(nil))
        await attendre { e.prise.compte }
        #expect(e.enTete == EnTete(T.jenVois(2), T.bougezPas, .yeux(.bas)))
        await attendre { e.partance != nil && e.prise.etape == .net }
        // Le même papier est encore devant lui : l'anneau ne repart pas.
        try await Task.sleep(for: .seconds(1.2))
        let deposes = await arrives()
        #expect(deposes == ["froid-1"] && !e.prise.compte && e.prise.pile.isEmpty)
        // On ne lui demande pas de ne plus bouger pour rien.
        #expect(e.devantLui == .encoreLui && e.enTete.sous != T.bougezPas)
    }

    /// Un livre, un écran : l'appareil le voit, mais il attend qu'il appuie.
    @Test func ceQuIlNeReconnaitPasAttendQuIlAppuie() async throws {
        let e = await ouvrir()
        appareil.seul = true
        appareil.reconnus = false
        appareil.devant = [Cliche(fichier: Data("livre".utf8), lecture: Lecture(nature: .ticket))]
        e.photographier(.papier(nil))
        await attendre { e.prise.etape == .net }
        #expect(e.enTete == EnTete(T.jeVois(.facture), T.touchez, .yeux(.bas)))
        try await Task.sleep(for: .seconds(1.2))
        #expect(!e.prise.compte && e.prise.pile.isEmpty && e.partance == nil)
        await e.declencher()
        await ranger(e)
        #expect(e.partance?.inconnu == true)
    }

    /// Le temps de lire, on lui demande seulement de ne pas bouger.
    @Test func ilLitAvantDeDecider() async throws {
        let e = await ouvrir()
        appareil.seul = true
        appareil.reconnus = nil
        appareil.devant = [try facture("froid-1", e)]
        e.photographier(.papier(nil))
        await attendre { e.prise.etape == .net }
        #expect(e.enTete == EnTete(T.jeVois(.facture), T.bougezPas, .yeux(.bas)) && !e.prise.compte && e.devantLui == .seLit)
    }

    /// Un document que le cabinet demande : il n'y a rien à reconnaître dessus, il part quand même tout seul.
    @Test func unDocumentDemandePartToutSeul() async throws {
        let e = await ouvrir()
        try demander(e)
        appareil.seul = true
        appareil.reconnus = false
        appareil.devant = [Cliche(fichier: image(2), lecture: Lecture(nature: .ticket))]
        e.photographier(.papier("carte-grise"))
        await attendre { e.prise.compte }
        #expect(e.enTete.sous == T.bougezPas)
        await attendre { e.prise.pile.count == 1 }
    }

    /// Un livre posé sur la table : pris tout seul, il ne part pas. S'il appuie, il part.
    @Test func ceQuiNEstPasUnPapierNePartPasToutSeul() async throws {
        let e = await ouvrir(), livre = Cliche(fichier: Data("livre".utf8), lecture: Lecture(nature: .ticket))
        appareil.devant = [livre]
        await e.declencher(seul: true)
        await ranger(e)
        let avant = await arrives()
        #expect(avant.isEmpty && e.prise.pile.isEmpty && e.partance == nil && e.parole == Paroles.pasUnPapier)
        await prendre([livre], e)
        let apres = await arrives()
        #expect(apres == [nil] && e.partance?.inconnu == true && e.mois?.reste == 7)
        // Un ticket dont le montant se lit part tout seul.
        var ticket = try facture("four-1", e)
        ticket.lecture.nature = .ticket
        appareil.devant = [ticket]
        await e.declencher(seul: true)
        await ranger(e)
        #expect(e.mois?.reste == 6)
    }

    /// Une deuxième page, un document demandé : même muets, ils sont attendus.
    @Test(arguments: [false, true]) func ceQuiEstAttenduPasseToujours(document: Bool) async throws {
        let e = await ouvrir(), muette = Cliche(fichier: image(2), lecture: Lecture(nature: .ticket))
        if document {
            try demander(e)
            e.photographier(.papier("carte-grise"))
        } else {
            await prendre([page(1)], e)
        }
        let avant = e.prise.pile.count
        appareil.devant = [muette]
        await e.declencher(seul: true)
        await attendre { e.lectures.isEmpty }
        #expect(e.prise.pile.count == avant + 1 && e.mot == nil)
    }

    // MARK: L'appareil photo, allumé ou éteint

    @Test func lAppareilSAllumeSurLaPhotoEtSEteintAilleurs() async throws {
        let e = await ouvrir()
        await attendre { appareil.allume }
        let ailleurs: [(aller: () -> Void, revenir: () -> Void)] = [
            ({ e.toucher(.achats) }, { e.toucher(.achats) }), ({ e.aller(.cartes) }, { e.aller(.photo) }), ({ e.montrer(.espace) }, { e.montrer(nil) }),
            ({ e.eclairer(.papier("gaz-1228")) }, { e.eteindre() }), ({ e.sortir() }, { e.rentrer() }),
        ]
        for (n, (partir, revenir)) in ailleurs.enumerated() {
            partir()
            #expect(!e.regarde && !appareil.allume, "\(n)")
            revenir()
            await attendre { appareil.allume }
            #expect(e.regarde, "\(n)")
        }
        e.verrouiller()
        #expect(!appareil.allume)
        await e.entrer()
        await attendre { appareil.allume }
        // Une question attend sa réponse : il ne regarde plus rien.
        await prendre([try douteuse("primeurs-1", e)], e)
        #expect(e.prise.pile.isEmpty && e.regarde)
        e.photographier(.papier("froid-1"))
        await prendre([try douteuse("froid-1", e)], e)
        #expect(e.prise.etape.demande && !appareil.allume)
    }

    /// La liste de ses fichiers cache l'appareil : il s'éteint, et se rallume s'il renonce.
    @Test func choisirUnFichierEteintLAppareil() async {
        let e = await ouvrir()
        await attendre { appareil.allume }
        e.choisir(.fichiers, pour: .papier(nil))
        #expect(e.selecteur == .fichiers && !e.regarde && !appareil.allume)
        e.selecteur = nil
        e.veiller()
        await attendre { appareil.allume }
    }

    /// Il referme la liste de ses fichiers sans rien choisir : l'appareil attend toujours le papier qu'il montrait.
    @Test func refermerLaListeSansChoisir() async {
        let e = await ouvrir()
        e.toucher(.achats)
        e.photographier(.papier("froid-1"))
        e.choisir(.fichiers, pour: e.prise.but)
        e.selecteur = nil
        e.renoncerChoix()
        #expect(e.prise.but == .papier("froid-1") && e.prise.retour == .pochette(.achats) && e.prise.origine == .photo)
        await attendre { appareil.allume }
        // Ouverte depuis une pochette, elle ne laisse rien derrière elle.
        e.toucher(.releves)
        e.choisir(.fichiers, pour: .papier("releve-12"))
        e.selecteur = nil
        e.renoncerChoix()
        #expect(e.prise.but == .papier(nil) && e.vue == .pochette(.releves) && !appareil.allume)
    }

    @Test func lIphoneRefuseLAppareilPhoto() async {
        appareil.coupe = true
        let e = await ouvrir()
        await attendre { e.prise.etape == .coupe }
        #expect(!e.prise.ouverte && e.antenne == .jaune)
        // Il l'a autorisé dans les réglages, et il revient.
        appareil.coupe = false
        e.sortir()
        e.rentrer()
        await attendre { e.prise.ouverte && appareil.allume }
    }

    // MARK: Où il est

    /// Toucher une pochette l'ouvre. La toucher encore ferme ses pages, puis la referme sur l'appareil photo.
    @Test func toucherUnePochette() async {
        let e = await ouvrir()
        e.toucher(.achats)
        #expect(e.vue == .pochette(.achats) && e.page == nil)
        e.ouvrir(.sansVous)
        e.ouvrir(.annee)
        #expect(e.chemin == [.sansVous, .annee])
        e.toucher(.achats)
        #expect(e.vue == .pochette(.achats) && e.page == nil)
        e.toucher(.releves)
        #expect(e.vue == .pochette(.releves))
        e.toucher(.releves)
        #expect(e.vue == .photo)
        // Une page s'ouvre dans la pochette qui la contient.
        e.ouvrir(.equipe, dans: .cabinet)
        #expect(e.vue == .pochette(.cabinet) && e.page == .equipe)
        e.revenir()
        #expect(e.vue == .pochette(.cabinet) && e.page == nil)
    }

    /// Il touche une ligne d'Achats, photographie sa facture, et retrouve Achats.
    @Test func depuisUneLigneIlYRetourne() async throws {
        let e = await ouvrir()
        e.toucher(.achats)
        e.ligne = "froid-1"
        e.photographier(.papier("froid-1"))
        #expect(e.vue == .photo && e.prise.retour == .pochette(.achats))
        #expect(e.enTete == EnTete("Froid Express", T.montrezCePapier, .yeux(.bas)))
        // Tant qu'il manque des pages, il reste devant l'appareil.
        await prendre([page(1)], e)
        #expect(e.vue == .photo && e.attendSuite)
        await prendre([page(2), page(3)], e)
        await attendre { e.vue == .pochette(.achats) }
        #expect(e.ligne == "froid-1" && e.prise.but == .papier(nil) && e.prise.retour == nil)
        #expect(e.achats.first { $0.id == "froid-1" }?.aEnvoyer == false)
        // Il change d'avis : l'appareil reprend tout ce qui vient.
        e.photographier(.papier("four-1"))
        e.toucher(.achats)
        #expect(e.prise.but == .papier(nil) && e.vises.isEmpty)
    }

    /// « Toutes » : il montre un papier et la retrouve. Une autre pochette, et la liste revient à ce qui manque.
    @Test func toutesLesFacturesRestentAffichees() async throws {
        let e = await ouvrir()
        #expect(!e.toutes)
        e.toucher(.achats)
        e.toutes = true
        e.photographier(.papier("four-1"))
        #expect(e.toutes)
        await prendre([try facture("four-1", e)], e)
        await attendre { e.vue == .pochette(.achats) }
        #expect(e.toutes)
        e.toucher(.releves)
        e.toucher(.achats)
        #expect(!e.toutes)
    }

    /// La croix d'une question : rien n'est gardé, et il retrouve sa ligne tout de suite.
    @Test func laCroixDUneQuestion() async throws {
        let e = await ouvrir()
        e.toucher(.achats)
        e.photographier(.papier("froid-1"))
        await prendre([try douteuse("froid-1", e)], e)
        e.renoncer()
        #expect(e.vue == .pochette(.achats) && e.prise.repose && e.enMain == nil && e.mois?.reste == 7)
        #expect(Reserve(dossier: dossier).piles(Vide.self).isEmpty)
        let deposes = await arrives()
        #expect(deposes.isEmpty)
    }

    // MARK: Les cartes

    private let toutes = [
        "papiers-banque", "papiers-caisse", "papiers-primeurs", "papiers-froid", "papiers-four", "question-virement-600", "lettre-lettre-2027", "heures-1", "annee-2026",
    ]

    @Test func lesCartesDansLOrdre() async throws {
        let e = await ouvrir()
        #expect(cartes(e) == toutes && e.carteDevant?.id == toutes[0])
        // Plus tard : elle repasse à la fin, la dernière remise en dernier.
        e.plusTard(try carte("papiers-banque", e))
        e.plusTard(try carte("papiers-froid", e))
        #expect(cartes(e) == toutes.filter { $0 != "papiers-banque" && $0 != "papiers-froid" } + ["papiers-banque", "papiers-froid"])
        // Chaque réponse retire sa carte.
        e.repondre(question: "Un achat")
        e.envoyerHeures()
        #expect(!cartes(e).contains("question-virement-600") && !cartes(e).contains("heures-1"))
    }

    /// « Je les ai » : la carte s'en va, et l'appareil attend ces papiers-là, un par un.
    @Test func ilPrometSesPapiers() async throws {
        let e = await ouvrir()
        e.aller(.cartes)
        e.jeLai(try carte("papiers-primeurs", e))
        #expect(e.promis == ["primeurs-1", "primeurs-2", "primeurs-3"] && !cartes(e).contains("papiers-primeurs") && e.vue == .cartes)
        #expect(e.mois?.reste == 7)
        e.aller(.photo)
        #expect(e.vises == e.promis && e.carteDevant?.id == "papiers-primeurs" && e.carteDevant?.paiement?.id == "primeurs-1")
        #expect(e.enTete == EnTete("Primeurs Lacroix", T.encore(3), .yeux(.bas)))
        await prendre([try facture("primeurs-1", e)], e)
        #expect(e.promis == ["primeurs-2", "primeurs-3"] && e.enTete == EnTete("Primeurs Lacroix", T.encore(2), .yeux(.bas)))
        // Son total ne se lit pas : ceux qu'il a promis passent devant.
        await prendre([Cliche(fichier: Data("sans total".utf8), lecture: Lecture(nature: .facture, fournisseur: "Primeurs Lacroix"))], e)
        guard case .doute(_, let choix) = e.prise.etape else { throw Inattendu(e) }
        #expect(choix.prefix(2) == ["primeurs-2", "primeurs-3"] && choix.count == 4)
        await e.trancher("primeurs-2")
        #expect(e.promis == ["primeurs-3"])
    }

    /// Ce qu'il a promis passe devant : l'appareil attend ce papier-là, pas le premier de la liste.
    @Test func lePapierPromisPasseDevant() async throws {
        let e = await ouvrir()
        e.aller(.cartes)
        e.jeLai(try carte("papiers-caisse", e))
        e.aller(.photo)
        guard case .papiers(let ids) = e.sujet.quoi else { throw Inattendu(e) }
        #expect(ids.first == "caisse-12" && ids.count == 7 && Set(ids).count == 7)
    }

    /// Tout est arrivé : l'appareil de la démonstration ne montre plus de papier, et l'accueil peut le dire.
    @Test func laTableResteVideQuandToutEstLa() async throws {
        let e = await ouvrir()
        let ou = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../Exemples/contrat-v1/courrier.json").standardizedFileURL
        let courrier = try Contrat.lire(Courrier.self, Data(contentsOf: ou)), facture = Lecture(nature: .facture)
        let exemple = AppareilExemple(AppareilExemple.Pile(papiers: [:], ticketCarte: facture, factureRetrouvee: facture, courrier: courrier, stock: .zero), vite: true)
        var avant: [Int] = [], apres: [Int] = []
        for await n in exemple.voir(e.sujet) { avant.append(n.nets) }
        toutRecevoir(e)
        #expect(e.sujet.quoi == .papiers([]))
        for await n in exemple.voir(e.sujet) { apres.append(n.nets) }
        #expect(avant == [0, 1] && apres == [0])
        #expect(e.prise.etape == .vise && e.enTete.titre == T.toutEstLa)
    }

    /// Le relevé ne se photographie pas : il se choisit dans ses fichiers, sans quitter les cartes.
    @Test func leReleveSeChoisitDansSesFichiers() async throws {
        let e = await ouvrir()
        e.aller(.cartes)
        e.jeLai(try carte("papiers-banque", e))
        #expect(e.selecteur == .fichiers && e.prise.but == .papier("releve-12") && e.promis.isEmpty)
        await choisir([releve(12)], e)
        let deposes = await arrives()
        #expect(deposes == ["releve-12"] && e.vue == .cartes && cartes(e).first == "papiers-caisse" && e.partance?.ou == .releves)
    }

    /// « Il m'en manque » : la carte se retourne, demande laquelle, puis pourquoi.
    @Test func ilNeLAPas() async throws {
        let e = await ouvrir()
        e.refuser(try carte("papiers-primeurs", e))
        #expect(e.vue == .cartes && e.dos == .lesquelles("primeurs"))
        e.demanderPourquoi("primeurs-2")
        #expect(e.dos == .pourquoi("primeurs-2"))
        await e.expliquer("primeurs-2", .personnelle)
        #expect(e.dos == nil && e.mois?.reste == 6 && e.mois?.sansPapier.map(\.id) == ["primeurs-2"])
        guard case .papiers(let f) = try carte("papiers-primeurs", e).quoi else { throw Inattendu(e) }
        #expect(f.paiements.map(\.id) == ["primeurs-1", "primeurs-3"])
        // Une seule : inutile de demander laquelle.
        e.jeNeLaiPas(try carte("papiers-four", e))
        #expect(e.dos == .pourquoi("four-1"))
        e.retourner()
        #expect(e.dos == nil && e.mois?.reste == 6)
        // Le relevé est obligatoire : il se remet seulement à plus tard.
        let banque = try carte("papiers-banque", e)
        #expect(!e.peutDireNon(banque) && Motif.proposes(pour: .releve).isEmpty)
        e.jeNeLaiPas(banque)
        #expect(e.dos == nil && cartes(e).last == "papiers-banque")
    }

    @Test func leBoutonDeLaPetiteCarte() async throws {
        let e = await ouvrir()
        e.ouvrir(try carte("question-virement-600", e))
        #expect(e.vue == .cartes)
        e.ouvrir(try carte("lettre-lettre-2027", e))
        #expect(e.lampe == .signature("lettre-2027"))
        e.eteindre()
        e.ouvrir(try carte("annee-2026", e))
        #expect(e.vue == .pochette(.achats) && e.page == .annee)
        e.aller(.photo)
        e.ouvrir(try carte("papiers-banque", e))
        #expect(e.selecteur == .fichiers && e.prise.but == .papier("releve-12"))
    }

    // MARK: Les pochettes

    /// Le mois demandé et le reste de l'année : la pastille, la pochette et la liste disent le même nombre.
    @Test func lesAchatsDuMoisEtDeLAnnee() async throws {
        let e = await ouvrir(), manquent = e.achats.filter(\.aEnvoyer).map(\.id)
        #expect(manquent.count == 75 && Set(["primeurs-1", "primeurs-2", "froid-1", "four-1", "primeurs-3"]).isSubset(of: manquent))
        #expect(e.parFournisseur.reduce(0) { $0 + $1.manquent } == 75)
        #expect(e.sansFactureDuMois == Montant(centimes: 136_342) && e.sansFacture == Montant(centimes: 4_503_742))
        #expect(Pochette.allCases.map { e.manquent($0) } == [2, 75, 1, 1])
        await prendre([try facture("froid-1", e)], e)
        await e.expliquer("four-1", .personnelle)
        let froid = try #require(e.achats.first { $0.id == "froid-1" }), four = try #require(e.achats.first { $0.id == "four-1" })
        #expect(froid.papier?.fournisseur == "Froid Express" && !froid.aEnvoyer && !four.aEnvoyer && four.papier == nil)
        // Son papier n'est pas compté une deuxième fois : celle de décembre, et celle de juillet qui manque encore.
        #expect(e.achats.count { $0.nom == "Froid Express" } == 2)
        #expect(e.sansFactureDuMois == Montant(centimes: 89_925) && e.manquent(.achats) == 73)
    }

    // MARK: Par fournisseur

    /// Une ligne par fournisseur, le plus gros de ce qui manque en haut. Une seule facture garde sa ligne à elle.
    @Test func uneLigneParFournisseur() async throws {
        let e = await ouvrir(), tous = e.parFournisseur, (ici, partis) = e.lignes(tous)
        #expect(tous.map(\.nom) == ["Loyer", "Halles Moreau", "Primeurs Lacroix", "Froid Express", "Lave-vaisselle loué", "Location du four"])
        #expect(tous.map(\.manquent) == [12, 28, 20, 2, 12, 1])
        #expect(ici.map(\.id) == ["chez-loyer", "chez-halles moreau", "chez-primeurs lacroix", "chez-froid express", "chez-lave vaisselle loue", "four-1"] && partis.isEmpty)
        // Lacroix : trois en décembre et dix-sept avant. Un relevé suffit pour le loyer.
        let lacroix = try #require(e.chez("primeurs lacroix")), loyer = try #require(e.chez("loyer"))
        #expect(e.resume(lacroix) == Textes.Pochettes.factures(20, .facture, "par carte") && e.combien(lacroix) == Textes.Accueil.factures(20, .facture, nil))
        #expect(loyer.geste.map(Textes.Bilan.resume) == e.resume(loyer) && e.combien(loyer) == Textes.Bilan.combien(12, .releve))
        // Sa page : un mois à la fois, janvier d'abord et décembre au bout.
        let mois = e.montres(lacroix)
        #expect(mois.compactMap(\.jour?.mois) == Array(1...12) && mois.last?.achats.map(\.id) == ["primeurs-1", "primeurs-2", "primeurs-3"])
        #expect(e.colonnes(lacroix).map(\.nombre) == [2, 1, 2, 2, 1, 2, 1, 2, 1, 1, 2, 3])
    }

    /// Toutes les factures d'un fournisseur, l'une après l'autre : chacune trouve sa ligne, celle du mois comme une plus ancienne.
    @Test func toutUnFournisseurALaSuite() async throws {
        let e = await ouvrir()
        e.ouvrir(chez: "froid express")
        e.photographier(.papier(nil), chez: "froid express")
        #expect(e.vises == ["froid-1", "froid-an-01"] && e.enTete == EnTete("Froid Express", T.encore(2), .yeux(.bas)))
        await prendre([try facture("froid-an-01", e)], e)
        // Il en reste une : l'appareil l'attend.
        #expect(e.vue == .photo && e.vises == ["froid-1"] && e.carteDevant?.id == "papiers-chez-froid express" && e.mois?.reste == 7)
        #expect(e.enTete == EnTete("Froid Express", T.montrezCePapier, .yeux(.bas)))
        await prendre([try facture("froid-1", e)], e)
        // La dernière : il retrouve la liste, pas une page vide.
        await attendre { e.vue == .pochette(.achats) }
        let deposes = await arrives()
        #expect(deposes == ["froid-an-01", "froid-1"] && e.page == nil && e.chez("froid express")?.manquent == 0 && e.manquent(.achats) == 73)
        #expect(e.geste("froid")?.etat == .recu && e.mois?.reste == 6)
    }

    /// Il touche une ligne chez un fournisseur : il y revient, et rien d'autre n'a bougé.
    @Test func depuisLaPageDUnFournisseur() async throws {
        let e = await ouvrir()
        e.ouvrir(chez: "primeurs lacroix")
        e.ligne = "lacroix-05"
        e.photographier(.papier("lacroix-05"))
        #expect(e.vises == ["lacroix-05"])
        await prendre([try facture("lacroix-05", e)], e)
        await attendre { e.vue == .pochette(.achats) }
        #expect(e.page == .fournisseur("primeurs lacroix") && e.ligne == "lacroix-05" && e.chez("primeurs lacroix")?.manquent == 19)
        #expect(e.geste("primeurs")?.recus == 1 && e.geste("primeurs")?.nombre == 17 && e.manquent(.achats) == 74 && e.mois?.reste == 7)
        // La facture qu'il vient de montrer reste sous ses yeux.
        #expect(e.montres(try #require(e.chez("primeurs lacroix"))).flatMap(\.achats).contains { $0.id == "lacroix-05" })
    }

    /// Le nom écrit sur la facture n'est pas celui de la banque : chez le fournisseur qu'il a touché, la somme et le jour suffisent.
    @Test func unAutreNomSurLaFacture() async throws {
        let e = await ouvrir()
        e.ouvrir(chez: "primeurs lacroix")
        e.photographier(.papier(nil), chez: "primeurs lacroix")
        var papier = try facture("lacroix-08", e)
        papier.lecture.fournisseur = "SARL Lacroix et fils"
        await prendre([papier], e)
        let deposes = await arrives()
        #expect(deposes == ["lacroix-08"] && e.chez("primeurs lacroix")?.manquent == 19 && e.vue == .photo)
    }

    /// Le mail parti, ses factures ne sont plus à chercher. Celles du mois, qu'il ne demandait pas, gardent leur case.
    @Test func leMailVautPourLeResteDeLAnnee() async throws {
        let e = await ouvrir(), geste = try #require(e.geste("primeurs"))
        e.ouvrir(chez: "primeurs lacroix")
        await e.ecrire(geste)
        let lacroix = try #require(e.chez("primeurs lacroix"))
        #expect(lacroix.manquent == 3 && lacroix.demandees == 17 && e.resume(lacroix) == Textes.Pochettes.resume(3, demandees: 17))
        #expect(e.manquent(.achats) == 58 && e.page == .fournisseur("primeurs lacroix"))
        // Il en retrouve une quand même.
        e.photographier(.papier("lacroix-02"))
        await prendre([try facture("lacroix-02", e)], e)
        await attendre { e.vue == .pochette(.achats) }
        #expect(e.chez("primeurs lacroix")?.demandees == 16 && e.manquent(.achats) == 58 && e.page == .fournisseur("primeurs lacroix"))
    }

    /// Tout est demandé chez ce fournisseur : sa page se referme, et il passe dans « Déjà demandées ».
    @Test func toutEstDemande() async throws {
        let e = await ouvrir(), loyer = try #require(e.geste("loyer"))
        e.ouvrir(chez: "loyer")
        await e.ecrire(loyer)
        let (ici, partis) = e.lignes(e.parFournisseur)
        #expect(e.page == nil && partis.map(\.id) == ["chez-loyer"] && ici.first?.id == "chez-halles moreau" && e.manquent(.achats) == 63)
        // Le mail n'était pas parti : elles reviennent toutes.
        e.seRaviser(loyer)
        #expect(e.chez("loyer")?.manquent == 12 && e.manquent(.achats) == 75 && e.lignes(e.parFournisseur).demandees.isEmpty)
    }

    /// « Continuer sans », en deux fois. Elles sortent toutes de la liste, et il peut changer d'avis.
    @Test func continuerSansToutUnFournisseur() async throws {
        let e = await ouvrir(), halles = try #require(e.geste("halles"))
        e.ouvrir(chez: "halles moreau")
        await e.passerOutre(halles)
        #expect(e.force == "halles" && e.manquent(.achats) == 75)
        await e.passerOutre(halles)
        #expect(e.chez("halles moreau")?.manquent == 0 && e.manquent(.achats) == 47 && e.page == nil)
        #expect(e.achats.count { $0.chez == "halles moreau" && $0.dit == .sansFacture } == 28)
        e.seRaviser(try #require(e.geste("halles")))
        #expect(e.manquent(.achats) == 75)
    }

    /// Une ancienne qu'il n'a pas : elle seule quitte la liste, et il peut changer d'avis.
    @Test func uneAncienneQuIlNAPas() async throws {
        let e = await ouvrir()
        e.ouvrir(chez: "halles moreau")
        await e.expliquer("halles-03", .perdue)
        #expect(e.chez("halles moreau")?.manquent == 27 && e.manquent(.achats) == 74 && e.mois?.reste == 7)
        #expect(e.achats.first { $0.id == "halles-03" }?.dit == .perdue && e.page == .fournisseur("halles moreau"))
        e.changer("halles-03")
        #expect(e.manquent(.achats) == 75 && e.geste("halles")?.nombre == 28)
    }

    /// Un fournisseur se cherche par son nom, une facture par sa somme : elle se montre toute seule, sans ouvrir son fournisseur.
    @Test func laRecherche() async throws {
        let e = await ouvrir(), tous = e.parFournisseur
        e.recherche = "moreau"
        #expect(e.lignes(tous).aEnvoyer.map(\.id) == ["chez-halles moreau"])
        e.recherche = "1240"
        #expect(e.lignes(tous).aEnvoyer.map(\.id) == ["froid-an-01"])
        e.recherche = "rien de tout ça"
        #expect(e.lignes(tous).aEnvoyer.isEmpty)
    }

    /// Un relevé pour l'année : en photo, il répond pour tout. En fichier, il attend que l'agent l'ouvre, sans rien annoncer.
    @Test(arguments: [false, true]) func unSeulPapierPourLAnnee(fichier: Bool) async throws {
        let e = await ouvrir(), releve = Lecture(nature: .facture, fournisseur: "SCI des Lilas")
        e.ouvrir(chez: "loyer")
        if fichier {
            e.choisir(.fichiers, pour: .geste("loyer"))
            await choisir([Cliche(fichier: Data("relevé".utf8), lecture: releve, origine: .fichier)], e)
            #expect(e.geste("loyer")?.etat == .lecture && e.parole == Paroles.fichierArrive && e.lampe == nil)
        } else {
            e.photographier(.geste("loyer"))
            await prendre([Cliche(fichier: Data("relevé".utf8), lecture: releve)], e)
            // Rien ne dit combien de pages il a : c'est lui qui le dit.
            #expect(e.attendSuite && e.vue == .photo)
            await cEstTout(e)
            await attendre { e.vue == .pochette(.achats) }
            #expect(e.geste("loyer")?.etat == .recu)
        }
        #expect(e.page == nil && e.manquent(.achats) == 63 && e.chez("loyer")?.manquent == 0)
        await e.charger()
        #expect(e.geste("loyer")?.etat == .recu && e.manquent(.achats) == 63)
    }

    /// Ils n'en donnent que le nombre : la facture se compte sans avoir sa ligne.
    private func sansListe(_ geste: Geste.ID, _ e: Espace) throws {
        let i = try #require(e.base.bilan?.gestes.firstIndex { $0.id == geste })
        e.base.bilan?.gestes[i].paiements = nil
        e.recalculer()
    }

    /// Ce qu'il a vendu n'est pas un achat.
    @Test func uneVenteNEstPasUnAchat() async {
        let e = await ouvrir()
        #expect(e.papier("mairie-0109")?.sens == .vente)
        #expect(!e.achats.contains { $0.papier?.sens == .vente })
    }

    /// Une personne qui ne fait qu'envoyer ne voit ni documents ni année, et ne décide pas à la place de qui dirige.
    @Test func envoyerSeulement() async throws {
        let societe = #"{"id": "pizza-soleil", "nom": "Pizza Soleil", "adresse_papiers": "", "droits": "factures"}"#
        let pizza = try Contrat.lire(Societe.self, Data(societe.utf8))
        await source.accueillir(pizza)
        let e = await ouvrir(), primeurs = try carte("papiers-primeurs", e)
        #expect(e.bilan == nil && cartes(e) == Array(toutes.prefix(6)) && e.manquent(.documents) == 0)
        #expect(!e.peutDireNon(primeurs))
        await prendre([try facture("froid-1", e)], e)
        #expect(e.mois?.reste == 6)
    }

    // MARK: Ce que dit l'accueil

    @Test func lEnTeteDuMois() async throws {
        let e = await ouvrir()
        // Il en manque aussi avant décembre : ce nombre-là ne parle que du mois.
        #expect(e.enTete == EnTete(T.ilManque(7), T.pour(12)) && e.antenne == .jaune)
        let annee = e.base.bilan
        e.base.bilan = nil
        e.recalculer()
        #expect(e.enTete == EnTete(T.ilManque(7), T.sansFacture(Montant(centimes: 136_342))))
        e.base.bilan = annee
        e.recalculer()
        e.changerReseau(false)
        #expect(e.enTete == EnTete(T.sansReseau, T.partiront(0), .desole))
        e.changerReseau(true)
        // Tout est arrivé : il reste une question, une signature, les heures et l'année.
        toutRecevoir(e)
        #expect(e.enTete == EnTete(T.toutEstLa, T.resteAFaire(questions: 1, signatures: 1, autres: 2), .content))
        e.base.mois?.question = nil
        e.base.bilan = nil
        e.baseGestion = nil
        e.recalculer()
        #expect(e.jeu.isEmpty && e.enTete == EnTete(T.merci("Nadia"), T.plusRien, .content) && e.antenne == .verte)
        #expect(e.moisFini)
        // Ses achats n'ont pas encore été lus : personne ne sait si tout est là.
        e.base.enPreparation = true
        e.recalculer()
        #expect(e.enTete == EnTete(T.bonjour("Nadia"), T.jePrepare) && !e.moisFini && e.antenne == .verte)
    }

    @Test func lEnTeteQuandIlVoitEtQuandIlLit() async throws {
        let e = await ouvrir()
        appareil.devant = [try facture("froid-1", e)]
        e.photographier(.papier(nil))
        await attendre { e.prise.etape == .net }
        #expect(e.enTete == EnTete(T.jeVois(.facture), T.bougezPas, .yeux(.bas)))
        appareil.lent = true
        await e.declencher()
        #expect(e.enLecture && e.enTete == EnTete(T.jeLis(.facture), T.suivante, .lire))
        await attendre { appareil.enLecture == 1 }
        appareil.rendre()
        await ranger(e)
        appareil.devant = []
        e.photographier(.courrier)
        #expect(e.enTete == EnTete(T.courrier, T.courrierSous, .yeux(.bas)))
        e.photographier(.stock)
        #expect(e.enTete == EnTete(T.stock, T.stockSous, .yeux(.bas)))
        e.photographier(.papier("releve-12"))
        #expect(e.enTete == EnTete(Textes.Envoi.duMois(.releve, 12), T.montrezCePapier, .yeux(.bas)))
        e.choisir(.fichiers, pour: .papier(nil))
        e.lire(3)
        #expect(e.enTete == EnTete(T.jeLesLis(3), T.ouvre, .lire))
    }

    @Test func leCabinetNeRepondPasALOuverture() async {
        await source.couper(true)
        let e = await ouvrir()
        #expect(e.etat == .panne && e.jeu.isEmpty && e.enTete == EnTete(T.panne, T.panneSous, .desole))
        await source.couper(false)
        await e.charger()
        #expect(e.etat == .pret && cartes(e) == toutes)
    }

    /// Sans réseau, ce qu'il note dans l'équipe se voit tout de suite, et reste après avoir fermé l'application.
    @Test func lEquipeSansReseau() async throws {
        let e = await ouvrir()
        e.reseau = false
        await source.couper(true)
        let s = try #require(e.equipe?.salaries.first)
        e.noter(Absence(genre: .conge, du: e.aujourdhui, au: e.aujourdhui), pour: s)
        e.envoyerHeures()
        #expect(e.equipe?.envoyees != nil && e.salarie(s.id)?.absences.count == 1)
        await source.couper(false)
        let apres = await ouvrir()
        #expect(apres.equipe?.envoyees != nil && apres.salarie(s.id)?.absences.count == 1)
    }

    /// Un point posé par erreur n'est pas une signature.
    @Test func signerAvecLeDoigt() async throws {
        let e = await ouvrir()
        let s = try #require(e.aSigner.first)
        e.eclairer(.signature(s.id))
        e.signe = true
        e.trace = [[.zero]]
        e.signer(s)
        #expect(e.signature(s.id)?.signeLe == nil)
        e.trace = [(0...30).map { CGPoint(x: Double($0) * 4, y: 40) }]
        // Pas encore ouverte, puis une seule page vue sur quatre : elle ne se signe pas.
        e.signer(s)
        #expect(e.signature(s.id)?.signeLe == nil)
        await e.ouvrir(lettre: s.id)
        let fichier = try #require(e.lettres[s.id]?.fichier)
        let pages = try #require(PDFDocument(data: fichier)).pageCount
        #expect(pages == 4)
        e.vues([0], de: pages, lettre: s.id)
        e.signer(s)
        #expect(e.signature(s.id)?.signeLe == nil && e.lettres[s.id]?.lue == false)
        e.vues([1, 2, 3], de: pages, lettre: s.id)
        #expect(e.lettres[s.id]?.lue == true)
        e.signer(s)
        #expect(e.signature(s.id)?.signeLe != nil && e.aSigner.isEmpty && !e.signe && e.trace.isEmpty)
    }

    /// La lettre de chaque client a sa longueur : la règle suit le document, jamais un nombre écrit d'avance.
    @Test func uneLettreDeToutesLesLongueurs() {
        for pages in [1, 2, 14, 40] {
            var l = Lettre(pages: pages, vues: Set(1..<pages))
            #expect(!l.lue && l.dejaVues == pages - 1)
            // Une page qui n'existe pas ne remplace pas celle qui manque.
            l.vues.insert(pages + 3)
            #expect(!l.lue)
            l.vues.insert(0)
            #expect(l.lue && l.dejaVues == pages)
        }
        #expect(!Lettre().lue)
    }

    /// Avec le vrai service de signature : sa page ne s'ouvre qu'à qui a tout lu.
    @Test func signerParLeService() async throws {
        let e = await ouvrir()
        let s = try #require(e.aSigner.first), page = try #require(URL(string: "https://exemple.fr/signer"))
        await source.passerParLeService(page)
        e.eclairer(.signature(s.id))
        await e.ouvrir(lettre: s.id)
        e.vues([0, 1, 2], de: 4, lettre: s.id)
        await e.allerSigner(s)
        #expect(notes.pages.isEmpty)
        e.vues([3], de: 4, lettre: s.id)
        await e.allerSigner(s)
        #expect(notes.pages == [page] && !e.signe)
        #expect(await source.pagesLues == [0, 1, 2, 3])
    }

    // MARK: L'écran suit

    /// SwiftUI redessine parfois une vue au moment où il la prévient : elle doit déjà lire la nouvelle valeur.
    @Test func uneVuePrevenueLitLaNouvelleValeur() async {
        let e = await ouvrir()
        withObservationTracking { _ = e.panneau } onChange: { [notes] in
            MainActor.assumeIsolated { notes.lues.append("\(e.panneau == .espace)") }
        }
        e.panneau = .espace
        withObservationTracking { _ = e.prise } onChange: { [notes] in
            MainActor.assumeIsolated { notes.lues.append("\(e.prise.etape == .lit)") }
        }
        e.prise.etape = .lit
        #expect(notes.lues == ["true", "true"])
    }

    // MARK: Rien ne se perd

    @Test func sansReseauPuisFermee() async throws {
        let e = await ouvrir()
        e.changerReseau(false)
        await prendre([try facture("froid-1", e)], e)
        #expect(e.mois?.reste == 6 && e.mois?.enRoute == 1 && e.mois?.recus == 29)
        #expect(e.attendent == 1 && e.enTete == EnTete(T.sansReseau, T.partiront(1), .desole))

        // L'application s'est fermée. Rouverte avec le réseau, elle l'envoie toute seule.
        let encore = await ouvrir()
        #expect(encore.mois?.enRoute == 1)
        await encore.rattraper()
        let deposes = await arrives()
        #expect(deposes == ["froid-1"])
        #expect(encore.mois?.enRoute == 0 && encore.mois?.recus == 30 && gardes.isEmpty)
    }

    /// Fermée pendant les quelques secondes où il pouvait annuler : il part à la réouverture.
    @Test func fermeeAvantLeDepart() async throws {
        let e = await ouvrir(delai: 60)
        await prendre([try facture("froid-1", e)], e)
        #expect(gardes.count == 1)
        let encore = await ouvrir()
        #expect(encore.mois?.reste == 6 && encore.mois?.enRoute == 1)
        await encore.rafraichir()
        let deposes = await arrives()
        #expect(deposes == ["froid-1"] && encore.mois?.recus == 30)
    }

    @Test func leCabinetNeRepondPas() async throws {
        let e = await ouvrir()
        await source.couper(true)
        await prendre([try facture("four-1", e)], e)
        #expect(e.attendent == 1 && e.mois?.reste == 6 && !e.rattrapable)

        await source.couper(false)
        await laisserPartir(e)
        #expect(e.attendent == 0 && e.mois?.reste == 6 && e.mois?.enRoute == 0)
    }

    /// Il ouvre une pochette pendant que la photo se lit : elle part quand même, et il reste où il est.
    @Test func ilOuvreUnePochettePendantLaLecture() async throws {
        let e = await ouvrir()
        appareil.lent = true
        appareil.devant = [try facture("froid-1", e)]
        await e.declencher()
        await attendre { appareil.enLecture == 1 }
        e.toucher(.achats)
        appareil.rendre()
        await ranger(e)
        let deposes = await arrives()
        #expect(deposes == ["froid-1"] && e.vue == .pochette(.achats) && e.envol == nil && e.mois?.reste == 6)
    }

    /// La page 1 attendait la suite, et l'application s'est fermée : elle l'attend encore en la rouvrant.
    @Test func lesPagesEnAttenteReviennent() async throws {
        let e = await ouvrir()
        await prendre([page(1)], e)
        let encore = await ouvrir()
        #expect(encore.prise.pile.count == 1 && encore.reste == .page(2, sur: 3) && encore.attendSuite)
        await prendre([page(2), page(3)], encore)
        let deposes = await source.deposes, seul = try #require(deposes.first)
        #expect(deposes.count == 1 && seul.paiement == "froid-1" && PDFDocument(data: seul.fichier)?.pageCount == 3)
        #expect(encore.mois?.reste == 6 && Reserve(dossier: dossier).piles(Vide.self).isEmpty)
    }

    /// L'application se ferme pendant que la photo se lit : elle était gardée dès le déclic, et elle part à la réouverture.
    @Test func laPhotoEstGardeeDesLeDeclic() async throws {
        let e = await ouvrir(), papier = try facture("froid-1", e)
        appareil.lent = true
        appareil.devant = [papier]
        await e.declencher()
        await attendre { appareil.enLecture == 1 }
        #expect(Reserve(dossier: dossier).piles(Vide.self).count == 1)
        appareil.devant = [papier]
        let encore = await ouvrir()
        await ranger(encore)
        let deposes = await arrives()
        #expect(deposes == ["froid-1"] && encore.mois?.reste == 6 && Reserve(dossier: dossier).piles(Vide.self).isEmpty)
        appareil.rendre()
    }

    /// Une question attendait sa réponse : elle se repose à la réouverture.
    @Test func laQuestionSeReposeEnRouvrant() async throws {
        let e = await ouvrir(), papier = try douteuse("froid-1", e)
        e.photographier(.papier("froid-1"))
        await prendre([papier], e)
        #expect(e.prise.etape == .doute(papier.lecture, ["froid-1"]))
        let encore = await ouvrir()
        await attendre { encore.prise.etape.demande }
        #expect(encore.prise.etape == .doute(papier.lecture, ["froid-1"]) && encore.mois?.reste == 7)
        await encore.trancher("froid-1")
        #expect(encore.mois?.reste == 6 && Reserve(dossier: dossier).piles(Vide.self).isEmpty)
    }

    @Test func effacerLesPages() async throws {
        let e = await ouvrir()
        await prendre([page(1)], e)
        e.effacerPile()
        #expect(e.prise.pile.isEmpty && e.prise.repose && e.parole == Paroles.efface && e.mois?.reste == 7)
        #expect(Reserve(dossier: dossier).piles(Vide.self).isEmpty)
        let deposes = await arrives()
        #expect(deposes.isEmpty)
    }

    /// « Je ne l'ai pas », puis il se ravise : sa ligne redevient à envoyer.
    @Test func uneReponseDonneeSeChange() async throws {
        let e = await ouvrir()
        await e.expliquer("froid-1", .personnelle)
        let dit = try #require(e.mois?.sansPapier.first)
        #expect(e.mois?.reste == 6 && dit.id == "froid-1" && dit.motif == .personnelle)
        #expect(e.achats.first { $0.id == "froid-1" }?.etat == .explique(.personnelle))
        e.changer("froid-1")
        #expect(e.mois?.reste == 7 && e.mois?.sansPapier.isEmpty == true && cartes(e).contains("papiers-froid"))
        // Ou il l'a retrouvée : il la photographie, sans rien changer d'abord.
        await e.expliquer("froid-1", .perdue)
        await attendre { e.carnet.isEmpty }
        await prendre([try facture("froid-1", e)], e)
        #expect(e.mois?.reste == 6 && e.mois?.expliques == 0)
    }

    @Test func lesReponsesPartentDansLOrdre() async {
        let e = await ouvrir()
        e.changerReseau(false)
        await e.expliquer("froid-1", .inconnue)
        e.changer("froid-1")
        e.repondre(question: "Un salaire")
        let avant = await source.reponses
        #expect(avant.isEmpty && e.carnet.count == 3)
        #expect(e.mois?.reste == 7 && e.mois?.questionOuverte == false)

        e.changerReseau(true)
        await attendre { e.carnet.isEmpty }
        let apres = await source.reponses
        let dans: [Reponse.Quoi] = [.explique(paiement: "froid-1", motif: .inconnue), .reprend(paiement: "froid-1"), .question(id: "virement-600", choix: "Un salaire")]
        #expect(apres == dans)
        #expect(e.mois?.questionOuverte == false)
    }

    @Test func uneQuestionRateeRevientSousSesDoigts() async {
        let e = await ouvrir(), question = "Où en est mon dossier ?"
        await source.couper(true)
        await e.demander(question)
        let restee = e.messages.contains { $0.texte == question }
        #expect(e.question == question && !restee && !e.attendReponse)
    }

    /// Le robot prépare la réponse, le cabinet la relit : elle arrive plus tard, à la place de la bulle qui attendait.
    @Test func laReponseArriveQuandLeCabinetLaRelue() async throws {
        let e = await ouvrir(), question = try #require(e.idees.first)
        await e.demander(question)
        #expect(e.messages.last?.auteur == .robot && e.messages.last?.texte == "" && e.nonLus == 0)

        let suite = try await source.conversation()
        e.recevoir(suite)
        #expect(e.messages.last?.auteur == .cabinet && e.messages.last?.source != nil)
        #expect(e.nonLus == 1 && e.manquent(.cabinet) == 2 && !e.decouvre && e.parole == Paroles.arrive(.reponse))

        // Il va la lire : le cabinet le sait.
        e.toucher(.cabinet)
        #expect(e.decouvre)
        e.voirReponses()
        #expect(e.nonLus == 0 && e.manquent(.cabinet) == 1)
        let lue = try #require(e.messages.last?.id)
        while await source.vues.isEmpty, !Task.isCancelled { await Task.yield() }
        let vues = await source.vues
        #expect(vues == [lue])
    }

    /// Une réponse que le cabinet ne prend pas ne disparaît pas en silence : la ligne revient, et le robot le dit.
    @Test func uneReponseRefuseeSeDit() async {
        let e = await ouvrir()
        await source.nePrendRien()
        await e.expliquer("froid-1", .inconnue)
        await attendre { e.carnet.isEmpty }
        #expect(e.mois?.reste == 7 && e.parole == Paroles.pasPris(e.collaborateur))
    }

    /// Le cabinet ferme son accès : l'application s'efface et le dit, même s'il restait des papiers à envoyer.
    @Test func leCabinetFermeLAcces() async {
        let e = await ouvrir()
        e.changerReseau(false)
        await e.expliquer("froid-1", .inconnue)
        await source.fermer()
        await e.charger()
        #expect(e.porte == .fermee && e.papiers.isEmpty && e.messages.isEmpty && e.carnet.isEmpty && e.societe == nil)
    }

    /// Fermé pendant que l'application dormait : elle le dit en s'ouvrant, sans laisser entrer, et la clé s'efface.
    @Test func lAccesFermePendantSonAbsence() async {
        _ = await ouvrir()
        await source.fermer()
        let e = await ouvrir(.confirmer)
        await e.entrer()
        #expect(e.porte == .fermee && e.fermePar == "AMP CONSEILS PARIS")
        var effacees = false
        while !effacees, !Task.isCancelled { effacees = await source.clesEffacees }
        #expect(effacees)
        // Il revient plus tard : on a pu lui rouvrir la porte.
        e.sortir()
        e.rentrer()
        #expect(e.porte == .mail)
    }

    /// Le cabinet ne montre rien avant son visage : le code mène quand même à la suite.
    @Test func leCodeNAttendPasSesComptes() async {
        await source.verrouiller()
        var services = Services.demonstration
        services.reconnaitre = { [source] in
            await source.reconnaitre()
            return true
        }
        let e = Espace(source: source, appareil: appareil, services: services, reserve: Reserve(dossier: dossier), horloge: { midi })
        e.mail = "nadia@exemple.fr"
        await e.recevoirCode()
        e.code = "123456"
        await e.essayerCode()
        #expect(e.porte == .confirmer && e.accueil == nil)
        await e.entrer()
        #expect(e.porte == .ouverte && e.etat == .pret && e.prenom == "Nadia")
    }

    /// L'adresse d'exemple ouvre la société d'exemple : le cabinet n'écrit à personne.
    @Test func lAdresseDExemple() async {
        let e = await ouvrir(.mail)
        e.versExemple = { $0 == Textes.Acces.exemple }
        e.mail = " nadia@exemple.fr "
        await e.recevoirCode()
        #expect(e.porte == .mail)
        e.mail = "une.autre@exemple.fr"
        await e.recevoirCode()
        #expect(e.porte == .code("une.autre@exemple.fr"))
    }

    @Test func leStockEcritALaMainReste() async throws {
        let e = await ouvrir(), geste = try #require(e.geste("stock")), stock = Montant(euros: 2_340)
        e.stock = stock
        e.ecrit(.stock)
        e.reprendreAnDernier(geste)
        #expect(e.stock == stock && e.repris == [.caisse])
        await e.passerOutre(geste)
        await attendre { e.carnet.isEmpty }
        // La caisse part vide : le cabinet sait qu'elle reste à vérifier.
        let reponses = await source.reponses, attendue = Reponse.Quoi.chiffres(annee: 2026, stock: stock, caisse: nil)
        #expect(reponses == [attendue])
        #expect(e.geste("stock")?.etat == .force)
    }

    // MARK: Rien ne s'annonce trop tôt

    /// Une floue : on le dit tout de suite, et les autres ne l'attendent pas.
    @Test func unePhotoFloueSeReprend() async throws {
        let e = await ouvrir()
        var floue = try facture("primeurs-1", e)
        floue.refus = .illisible
        await prendre([floue], e)
        #expect(e.prise.refaire == 1 && e.ratees == 1 && e.prise.pile.isEmpty && e.enTete == EnTete(T.floue, T.encoreUneFois, .yeux(.bas)))
        await prendre([try facture("primeurs-1", e), try facture("froid-1", e)], e)
        let deposes = await arrives()
        #expect(deposes == ["primeurs-1", "froid-1"] && e.prise.refaire == 0 && e.mois?.reste == 5)
    }

    @Test func unIllisibleNArretePasLesAutres() async throws {
        let e = await ouvrir(), illisible = Cliche(lecture: Lecture(nature: .facture), refus: .illisible)
        await prendreEnsemble([illisible, try facture("froid-1", e)], e)
        #expect(e.prise.refaire == 1 && e.mois?.reste == 6)
        // Et dans des fichiers choisis d'un coup.
        e.choisir(.fichiers, pour: .papier(nil))
        await choisir([illisible, try facture("four-1", e)], e)
        let deposes = await arrives()
        #expect(deposes == ["froid-1", "four-1"] && e.parole == Paroles.presque(1))
    }

    @Test func unFichierIllisibleSeRemplace() async throws {
        let e = await ouvrir()
        e.choisir(.fichiers, pour: .papier("releve-12"))
        await choisir([Cliche(lecture: Lecture(nature: .releve), origine: .fichier, refus: .illisible)], e)
        #expect(e.prise.etape == .refus(.illisible) && e.parole == Paroles.refuse(.illisible) && e.mois?.reste == 7)
        e.reprendrePhoto()
        #expect(e.selecteur == .fichiers && e.prise.but == .papier("releve-12"))
        await choisir([releve(12)], e)
        #expect(e.mois?.reste == 6)
    }

    @Test func leCabinetNArrivePasALeLire() async throws {
        let e = await ouvrir()
        await source.refuser(.illisible)
        await prendre([try facture("froid-1", e)], e)
        // Sa ligne est revenue dans la liste, et le robot dit pourquoi.
        #expect(e.mois?.reste == 7 && e.mois?.enRoute == 0 && e.parole == Paroles.refuse(.illisible))
    }

    @Test func leMemePapierDeuxFois() async throws {
        let e = await ouvrir(), papier = try facture("froid-1", e)
        await prendre([papier], e)
        await prendre([papier], e)
        let deposes = await arrives()
        #expect(deposes.count == 1 && e.partance?.deja == true && !e.rattrapable && e.mois?.reste == 6)
    }

    /// Le cabinet l'a déjà, d'une autre photo : rien ne part. S'il y tient, « Renvoyer ».
    @Test(arguments: [0, 2.5]) func laMemeFactureUneAutrePhoto(delai: Double) async throws {
        let e = await ouvrir(delai: delai), connue = try #require(e.papiers.first { $0.id == "halles-1222" })
        let autre = Cliche(fichier: Data("une autre photo".utf8), lecture: Lecture(nature: .facture, fournisseur: "HALLES MOREAU", jour: connue.jour, montant: connue.montant, numero: "HM-1222"))
        await prendre([autre], e)
        let rien = await arrives()
        #expect(rien.isEmpty && e.partance?.deja == true && e.partance?.renvoyable == true && !e.rattrapable && e.mois?.reste == 7 && e.file.enAttente == 0)
        await e.renvoyer()
        #expect(e.partance?.deja == false && e.partance?.renvoyable == false && e.rattrapable == (delai > 0))
        if delai > 0 { e.annulerDepart() }
        let deposes = await arrives()
        #expect(deposes == (delai > 0 ? [] : [nil]))
    }

    /// Un papier que le cabinet a déjà, au milieu des autres : il part avec eux, et ne prend pas leur paiement.
    @Test func laMemeFactureAuMilieuDesAutres() async throws {
        let e = await ouvrir(), connue = try #require(e.papiers.first { $0.id == "halles-1222" })
        let autre = Cliche(fichier: Data("une autre photo".utf8), lecture: Lecture(nature: .facture, fournisseur: "Halles Moreau", jour: connue.jour, montant: connue.montant))
        await prendreEnsemble([autre, try facture("froid-1", e)], e)
        let deposes = await arrives()
        #expect(deposes.count == 2 && deposes.contains("froid-1") && deposes.contains(nil) && e.mois?.reste == 6)
    }

    /// Deux tickets sur la même photo : le cabinet en fait deux papiers, et la photo quitte la liste.
    @Test func laPhotoDeDeuxTickets() async throws {
        let e = await ouvrir(), photo = try #require(e.papiers.first)
        var (un, deux) = (photo, photo)
        (un.id, un.parent, deux.id, deux.parent) = ("un", photo.id, "deux", photo.id)
        e.recevoir([un, deux] + e.papiers.dropFirst())
        #expect(e.papiers.prefix(2).map(\.id) == ["un", "deux"] && !e.papiers.contains { $0.id == photo.id })
    }

    /// La même page, photographiée deux fois : la deuxième s'en va, que la première attende sa suite ou soit déjà partie.
    @Test(arguments: [true, false]) func laMemePageNeComptePasDeuxFois(attend: Bool) async throws {
        let e = await ouvrir()
        let lignes = ["Froid Express", "Facture du 12 décembre 2026", "Entretien de la vitrine", "TVA 47,36"] + (attend ? ["Page 1 sur 3"] : ["Total TTC 284,17 €"])
        let lecture = Lecture(lignes: lignes, connus: ["Froid Express"])
        for n in [1, 2] { await prendre([Cliche(fichier: image(n), lecture: lecture, lignes: lignes)], e) }
        let deposes = await arrives()
        #expect(deposes == (attend ? [] : ["froid-1"]) && e.prise.pile.count == (attend ? 1 : 0) && e.parole == Paroles.dejaRecue)
    }

    @Test func unTicketDeCarteToucheDeuxFoisNePartQuUneFois() async throws {
        let e = await ouvrir()
        var papier = try facture("froid-1", e)
        papier.lecture.nature = .ticketCarte
        let ticket = papier.lecture
        e.photographier(.papier("froid-1"))
        await prendre([papier], e)
        #expect(e.prise.etape == .carte(ticket, force: false) && e.parole == Paroles.ticketCarte)
        e.avertir(ticket)
        #expect(e.prise.etape == .carte(ticket, force: true))
        let premier = Task { await e.accepterTicket(ticket) }, second = Task { await e.accepterTicket(ticket) }
        await premier.value
        await second.value
        let deposes = await arrives()
        #expect(deposes.count == 1)
        // Il prouve le paiement, pas l'achat : la dépense reste, sans sa facture.
        #expect(e.mois?.expliques == 1 && e.mois?.recus == 29)
    }

    @Test func uneFactureSurDixSept() async throws {
        let e = await ouvrir()
        try sansListe("primeurs", e)
        let mars = Lecture(nature: .facture, fournisseur: "Primeurs Lacroix", jour: Jour(annee: 2026, mois: 3, jour: 8), montant: Montant(centimes: 21_460))
        e.ouvrir(.annee, dans: .achats)
        e.ouvrir(.geste("primeurs"))
        e.photographier(.geste("primeurs"))
        await prendre([Cliche(fichier: Data("mars".utf8), lecture: mars)], e)
        // La suivante se prend dans la foulée.
        #expect(e.geste("primeurs")?.recus == 1 && e.geste("primeurs")?.etat == nil && e.geste("primeurs")?.aTrouver == 16)
        #expect(e.vue == .photo && e.prise.but == .geste("primeurs") && e.enTete == EnTete("Primeurs Lacroix", T.montrezCePapier, .yeux(.bas)))
        e.toucher(.achats)
        #expect(e.page == .geste("primeurs") && e.prise.but == .papier(nil))
    }

    /// Une seule facture suffisait : il retrouve la route de l'année.
    @Test func leGesteRegleRameneALAnnee() async throws {
        let e = await ouvrir()
        try sansListe("froid", e)
        e.ouvrir(.annee, dans: .achats)
        e.ouvrir(.geste("froid"))
        e.photographier(.geste("froid"))
        await prendre([Cliche(fichier: Data("juillet".utf8), lecture: Lecture(nature: .facture, fournisseur: "Froid Express", montant: Montant(centimes: 124_000)))], e)
        await attendre { e.vue == .pochette(.achats) }
        #expect(e.geste("froid")?.etat == .recu && e.chemin == [.annee] && e.mois?.reste == 7)
    }

    // MARK: Trouver la bonne ligne

    /// Le total ne se lit pas : la ligne qu'il a touchée passe devant, puis les plus récentes, et il montre la bonne.
    @Test func unDouteDemande() async throws {
        let e = await ouvrir(), papier = Lecture(nature: .facture, fournisseur: "Primeurs Lacroix")
        e.photographier(.papier("primeurs-3"))
        await prendre([Cliche(fichier: Data("une".utf8), lecture: papier)], e)
        #expect(e.prise.etape == .doute(papier, ["primeurs-3", "lacroix-17", "primeurs-1", "primeurs-2"]) && e.mois?.reste == 7)
        await e.trancher("primeurs-1")
        #expect(e.mois?.reste == 6)
        // Aucune de celles-là : le cabinet s'en occupe.
        await prendre([Cliche(fichier: Data("deux".utf8), lecture: papier)], e)
        await e.trancher(nil)
        let deposes = await arrives()
        #expect(deposes == ["primeurs-1", nil] && e.partance?.inconnu == true && e.mois?.reste == 6)
    }

    @Test func leReleveDUnAutreMoisPeutPartirQuandMeme() async throws {
        let e = await ouvrir(), novembre = releve(11)
        e.photographier(.papier("releve-12"))
        await prendre([novembre], e)
        // Rien ne dit combien de pages il a : après la première, il montre la suivante, ou touche « C'est tout ».
        #expect(e.attendSuite && e.laSuite && e.pageSuivante == 2)
        await cEstTout(e)
        #expect(e.prise.etape == .autreMois(novembre.lecture, "releve-12") && e.mois?.reste == 7)
        #expect(e.parole == Paroles.autreMois(lu: novembre.lecture.mois, voulu: Jour.fin(duMois: 12, 2026)))
        await e.trancher("releve-12")
        let deposes = await arrives()
        #expect(deposes == ["releve-12"] && e.mois?.reste == 6)
    }

    @Test func lesTicketsDeChaqueSoirVontSurLeMemeMois() async throws {
        let e = await ouvrir()
        e.photographier(.papier("caisse-12"))
        await prendre([soir(5)], e)
        #expect(e.prise.etape == .partiel(soir(5).lecture, "caisse-12"))
        await e.trancher("caisse-12")
        #expect(e.mois?.reste == 6)
        // Le suivant ne se discute plus.
        await prendre([soir(6)], e)
        let deposes = await arrives()
        #expect(deposes == ["caisse-12", "caisse-12"] && e.mois?.reste == 6 && !e.prise.etape.demande)
    }

    @Test func seulementUnTicketParJour() async throws {
        let e = await ouvrir()
        await e.expliquer("caisse-12", .tousLesJours)
        #expect(e.vue == .photo && e.prise.parJour && e.mois?.reste == 7)
        await prendre([soir(5), soir(6), soir(7)], e)
        let deposes = await arrives()
        #expect(deposes == ["caisse-12", "caisse-12", "caisse-12"] && e.mois?.reste == 6)
        #expect(e.prise.parJour && e.prise.but == .papier("caisse-12"))
    }

    /// Le robot lui montre où, et la ligne attend toujours son papier.
    @Test func ouLeTrouverNeFermeRien() async throws {
        let e = await ouvrir(), avant = e.messages.count
        let banque = try #require(e.mois?.duMois.first { $0.nature == .releve })
        await e.montrerOu(banque.manquants.first?.jour, banque)
        #expect(e.vue == .pochette(.cabinet) && e.messages.count == avant + 2 && e.mois?.reste == 7)
        let reponses = await source.reponses.count
        #expect(reponses == 0)
    }

    /// Une lettre au milieu des factures n'est pas une dépense : elle s'ouvre, et le robot l'explique.
    @Test func uneLettreDevantLAppareil() async throws {
        let e = await ouvrir()
        await prendre([Cliche(fichier: Data("lettre".utf8), lecture: Lecture(nature: .courrier, fournisseur: "Service des impôts"))], e)
        guard case .courrier(let id)? = e.lampe else { throw Inattendu(e) }
        #expect(e.messages.last?.id == id && e.messages.last?.courrier != nil && e.mois?.reste == 7)
        let genres = await source.deposes.map(\.genre)
        #expect(genres == [.courrier])
    }

    // MARK: Plusieurs pages, et des factures à la suite

    /// La première dit « Page 1 sur 3 » : le robot demande les autres, puis une seule facture part.
    @Test func troisPagesUneSeuleFacture() async throws {
        let e = await ouvrir()
        await prendre([page(1)], e)
        #expect(e.reste == .page(2, sur: 3) && e.attendSuite && e.laSuite && e.pageSuivante == 2)
        #expect(e.enTete == EnTete(T.page(2, sur: 3), T.laSuite, .yeux(.bas)))
        let avant = await arrives()
        #expect(avant.isEmpty && e.mois?.reste == 7)
        await prendre([page(2), page(3)], e)
        let deposes = await source.deposes, seul = try #require(deposes.first)
        #expect(deposes.count == 1 && seul.paiement == "froid-1" && e.mois?.reste == 6 && e.prise.pile.isEmpty)
        #expect(seul.lecture.montant == Montant(centimes: 28_417) && seul.lecture.fournisseur == "Froid Express")
        #expect(PDFDocument(data: seul.fichier)?.pageCount == 3)
    }

    /// Entre deux pages, la carte du papier commencé reste là : celle du mois ne revient pas une seconde.
    @Test func laCarteResteEntreDeuxPages() async throws {
        let e = await ouvrir()
        appareil.devant = [page(1), page(2)]
        await e.declencher()
        await attendre { e.attendSuite && e.prise.etape == .net }
        // La suite est devant lui : il ne la demande plus.
        #expect(e.pagesEnMain && e.enTete == EnTete(T.page(2, sur: 3), T.bougezPas, .yeux(.bas)))
        appareil.lent = true
        await e.declencher()
        #expect(e.enLecture && !e.attendSuite && e.pagesEnMain && e.enTete == EnTete(T.jeLis(.facture), T.suivante, .lire))
        await attendre { appareil.enLecture == 1 }
        appareil.rendre()
        await attendre { e.attendSuite }
        #expect(e.pagesEnMain && e.enTete == EnTete(T.page(3, sur: 3), T.laSuite, .yeux(.bas)))
    }

    /// Une facture d'une page, une de trois, une autre d'une page : trois factures, sans rien toucher d'autre que le déclencheur.
    @Test func plusieursFacturesDePlusieursPages() async throws {
        let e = await ouvrir()
        for papier in [try facture("primeurs-1", e), page(1), page(2), page(3), try facture("primeurs-2", e)] { await prendre([papier], e) }
        let deposes = await source.deposes
        #expect(deposes.map(\.paiement) == ["primeurs-1", "froid-1", "primeurs-2"] && e.mois?.reste == 4)
        #expect(PDFDocument(data: deposes[1].fichier)?.pageCount == 3)
    }

    @Test func uneRafaleEtChacunPart() async throws {
        let e = await ouvrir()
        await prendre([try facture("primeurs-1", e), try facture("primeurs-2", e), try facture("froid-1", e)], e)
        let deposes = await arrives()
        #expect(deposes == ["primeurs-1", "primeurs-2", "froid-1"] && e.declics == 3 && e.mois?.reste == 4)
        #expect(Reserve(dossier: dossier).piles(Vide.self).isEmpty)
    }

    @Test func deuxPapiersCoteACoteFontDeuxPapiers() async throws {
        let e = await ouvrir(delai: 60)
        await prendreEnsemble([try facture("primeurs-1", e), try facture("four-1", e)], e)
        #expect(e.partance?.envois.count == 2 && e.partance?.photos.count == 1 && e.mois?.reste == 5)
        // Une seule photo : « Annuler » ramène les deux.
        e.annulerDepart()
        #expect(e.mois?.reste == 7)
        await prendreEnsemble([try facture("primeurs-1", e), try facture("four-1", e)], e)
        await laisserPartir(e)
        let deposes = await arrives()
        #expect(deposes == ["primeurs-1", "four-1"])
    }

    /// Il n'a que la première page : « C'est tout », et il montre à quel paiement elle va.
    @Test func cEstToutSansLesAutresPages() async throws {
        let e = await ouvrir(), une = page(1)
        await prendre([une], e)
        await cEstTout(e)
        #expect(e.prise.etape == .doute(une.lecture, ["froid-1"]))
        await e.trancher("froid-1")
        let deposes = await arrives()
        #expect(deposes == ["froid-1"] && e.mois?.reste == 6 && e.prise.repose)
    }

    /// « C'est tout », puis il retrouve la suite : elle rejoint la page qui n'était pas encore partie.
    @Test func laPageDeuxRejointCelleQuiPartait() async throws {
        let e = await ouvrir(delai: 60)
        var une = page(1)
        une.lecture.montant = Montant(centimes: 28_417)
        await prendre([une], e)
        await cEstTout(e)
        #expect(e.rattrapable && e.mois?.reste == 6)
        await prendre([page(2)], e)
        #expect(e.partance == nil && e.prise.tas.map(\.count) == [2] && e.pageSuivante == 3 && e.mois?.reste == 7)
        await prendre([page(3)], e)
        #expect(e.partance?.photos.count == 3)
        await laisserPartir(e)
        let deposes = await source.deposes, seul = try #require(deposes.first)
        #expect(deposes.count == 1 && seul.paiement == "froid-1" && PDFDocument(data: seul.fichier)?.pageCount == 3)
    }

    /// Le cabinet demande une carte grise.
    private func demander(_ e: Espace, _ id: String = "carte-grise", _ nom: String = "Carte grise") throws {
        let f = try Contrat.lire(Fournisseur.self, Data(#"{"id": "document-\#(id)", "nom": "\#(nom)", "nature": "document", "ou": "", "paiements": [{"id": "\#(id)"}]}"#.utf8))
        e.base.mois?.fournisseurs.append(f)
        e.base.mois?.attendus += 1
        e.recalculer()
    }

    /// Ses photos sont les pages du document, et rien de ce qu'elles portent ne le fait prendre pour autre chose.
    @Test(arguments: [false, true]) func unDocumentDemande(ailleurs: Bool) async throws {
        let e = await ouvrir()
        try demander(e)
        #expect(e.mois?.reste == 8 && e.manquent(.documents) == 2 && cartes(e).first == "papiers-document-carte-grise" && !e.nomsConnus.contains("Carte grise"))
        e.toucher(.documents)
        e.photographier(.papier("carte-grise"))
        // « À conserver » ressemble à un ticket de carte, et le montant à celui d'une facture.
        let recto = Cliche(fichier: image(1), lecture: Lecture(nature: .ticketCarte, fournisseur: "Froid Express", montant: Montant(centimes: 28_417)), lignes: ["À conserver"])
        let verso = Cliche(fichier: image(2), lecture: Lecture(nature: .facture, fournisseur: "Froid Express", montant: Montant(centimes: 28_417), numero: "12"), lignes: ["Froid Express", "Facture 12"])
        await prendre([recto], e)
        #expect(e.laSuite && e.attendSuite && e.reste == .rien && e.enTete == EnTete(T.page(2, sur: nil), T.suiteOuFini, .yeux(.bas)))
        if ailleurs {
            // Il commence autre chose pendant que la deuxième se lit encore : elles partent quand même, ensemble.
            appareil.lent = true
            appareil.devant = [verso]
            await e.declencher()
            await attendre { appareil.enLecture == 1 }
            e.photographier(.papier(nil))
            #expect(e.prise.pile.isEmpty)
            appareil.rendre()
            await attendre { e.mois?.reste == 7 && e.file.enAttente == 0 }
        } else {
            await prendre([verso], e)
            #expect(e.prise.papiers == 1 && e.prise.pile.count == 2)
            await cEstTout(e)
            await attendre { e.vue == .pochette(.documents) }
        }
        let deposes = await source.deposes, seul = try #require(deposes.first)
        #expect(deposes.count == 1 && seul.paiement == "carte-grise" && PDFDocument(data: seul.fichier)?.pageCount == 2)
        #expect(seul.lecture.nature == .document && seul.lecture.fournisseur == "Carte grise" && seul.lecture.montant == nil && seul.lecture.jour == nil)
        #expect(e.mois?.reste == 7 && e.mois?.documents.isEmpty == true)
    }

    /// Il ne dit rien : le titre du papier suffit à trouver qui l'a demandé, et une seule feuille n'attend pas la suite.
    @Test func unDocumentTrouveSaDemandeToutSeul() async throws {
        let e = await ouvrir()
        try demander(e, "vigilance", "Attestation de vigilance")
        let lignes = ["Urssaf", "ATTESTATION DE VIGILANCE", "Délivrée le 4 janvier 2027", "Masse salariale 284,17 €"]
        await prendre([Cliche(fichier: image(1), lecture: Lecture(lignes: lignes, connus: e.nomsConnus), lignes: lignes)], e)
        let deposes = await source.deposes, seul = try #require(deposes.first)
        #expect(deposes.count == 1 && seul.paiement == "vigilance" && seul.lecture == Lecture(nature: .document, fournisseur: "Attestation de vigilance"))
        #expect(e.mois?.reste == 7 && e.partance?.ou == .documents && e.partance?.inconnu == false)
    }

    /// Un avis de CFE part comme une lettre. Si le cabinet le demande, il répond à sa demande.
    @Test(arguments: [false, true]) func unAvisDImpot(demande: Bool) async throws {
        let e = await ouvrir()
        if demande { try demander(e, "cfe", "Avis de CFE") }
        let lignes = ["FINANCES PUBLIQUES", "AVIS D'IMPOT", "CFE 2026", "Montant à payer 612,00 €"]
        await prendre([Cliche(fichier: image(1), lecture: Lecture(lignes: lignes, connus: e.nomsConnus), lignes: lignes)], e)
        if demande {
            await cEstTout(e)
            let deposes = await arrives()
            #expect(deposes == ["cfe"] && e.mois?.reste == 7)
        } else {
            let deposes = await source.deposes
            #expect(deposes.allSatisfy { $0.paiement == nil } && e.mois?.reste == 7)
        }
    }

    /// Il va plus vite que la lecture : la page 2 retrouve sa facture toute seule.
    @Test func plusViteQueLaLecture() async throws {
        let e = await ouvrir()
        appareil.lent = true
        appareil.devant = [page(1), page(2)]
        await e.declencher()
        await attendre { appareil.enLecture == 1 }
        await e.declencher()
        await attendre { appareil.enLecture == 2 }
        #expect(e.prise.papiers == 2)
        appareil.rendre(1)
        await attendre { e.lectures.count == 1 }
        appareil.rendre()
        await attendre { e.lectures.isEmpty }
        #expect(e.prise.tas.map(\.count) == [2] && e.pageSuivante == 3)
    }

    /// Il tourne la page pendant que la première se lit. La page 2 ne dit rien d'elle-même : elle part toute seule dès qu'on sait que c'est la suite.
    @Test func laPageSuivantePartDesQueLaPremiereEstLue() async throws {
        let e = await ouvrir()
        appareil.seul = true
        appareil.lent = true
        appareil.devant = [page(1), page(2)]
        await e.declencher()
        await attendre { appareil.enLecture == 1 && e.prise.etape == .net }
        e.prise.nouveau = true
        e.prise.reconnus = false
        e.juger()
        #expect(e.devantLui == .attendQuIlAppuie && !e.prise.compte)
        appareil.rendre()
        await attendre { e.prise.compte }
        #expect(e.enTete == EnTete(T.page(2, sur: 3), T.bougezPas, .yeux(.bas)))
        await attendre { e.prise.pile.count == 2 }
        await attendre { appareil.enLecture == 1 }
        appareil.rendre()
    }

    /// Prises dans le désordre, dont une deux fois : le cabinet les reçoit dans l'ordre.
    @Test func lesPagesSeRangent() {
        let pages = [page(2), page(1), page(3), page(1)]
        #expect(Assemblage.ranger(pages).map(\.lecture.folio.numero) == [1, 2, 3])
        var muette = pages[0]
        muette.lecture.folio = Folio()
        #expect(Assemblage.ranger([pages[2], muette]) == [pages[2], muette])
    }

    // MARK: Chacun chez soi

    @Test func changerDeSocieteNeMelangeRien() async throws {
        let e = await ouvrir(), autre = try #require(e.accueil?.societes.last)
        e.changerReseau(false)
        await prendre([try facture("froid-1", e)], e)
        e.changerReseau(true)
        e.changerSociete(autre)
        #expect(e.mois == nil && e.papiers.isEmpty && e.partance == nil && e.jeu.isEmpty && e.etat == .ouvre)
        await attendre { e.etat == .pret && e.file.enAttente == 0 }
        #expect(e.societe?.id == autre.id && e.mois == nil && e.papiers.isEmpty)
        // La facture est arrivée chez la première.
        let deposes = await source.deposes.map(\.societe)
        #expect(deposes == ["pizza-soleil"])
    }

    /// Une page attendait sa suite : elle reste chez la société où il l'a prise.
    @Test func lesPagesRestentDansLeurSociete() async throws {
        let e = await ouvrir(), une = try #require(e.accueil?.societes.first), autre = try #require(e.accueil?.societes.last)
        await prendre([page(1)], e)
        e.changerSociete(autre)
        await attendre { e.etat == .pret }
        #expect(e.prise.pile.isEmpty)
        e.changerSociete(une)
        await attendre { e.etat == .pret }
        #expect(e.prise.pile.count == 1 && e.attendSuite)
    }

    /// Il change de société pendant que sa photo se lit : elle part chez celle où il l'a prise.
    @Test func laPhotoPartChezLaSocieteQuIlQuitte() async throws {
        let e = await ouvrir(), autre = try #require(e.accueil?.societes.last)
        appareil.lent = true
        appareil.devant = [try facture("froid-1", e)]
        await e.declencher()
        await attendre { appareil.enLecture == 1 }
        e.changerSociete(autre)
        appareil.rendre()
        await attendre { e.etat == .pret && Reserve(dossier: dossier).piles(Vide.self).isEmpty }
        let deposes = await source.deposes.map(\.societe)
        #expect(deposes == ["pizza-soleil"] && e.societe?.id == autre.id && e.prise.pile.isEmpty && e.papiers.isEmpty)
    }

    @Test func leDoutePasseParLeVerrou() async throws {
        let e = await ouvrir(), papier = try douteuse("froid-1", e)
        e.photographier(.papier("froid-1"))
        await prendre([papier], e)
        e.verrouiller()
        #expect(e.porte == .confirmer)
        await e.entrer()
        #expect(e.prise.etape == .doute(papier.lecture, ["froid-1"]))
        await e.trancher("froid-1")
        #expect(e.mois?.reste == 6)
    }

    // MARK: Depuis une autre application

    /// « Partager, puis NumetiKab » : la petite fenêtre garde les fichiers, et se ferme.
    private func partager(_ fichiers: [(nom: String, texte: String)], reseau: Bool = true, par voie: Colis.Voie = .exemple) async -> Colis {
        let c = Colis(reserve: Reserve(dossier: dossier), voie: voie, fige: true) { [notes] in notes.fermetures += 1 }
        await c.recevoir(fichiers.map { f in { Colis.Document(Data(f.texte.utf8), nom: f.nom) } })
        await c.partir(reseau: reseau)
        return c
    }

    private var gardes: [Reserve.Garde] { Reserve(dossier: dossier).papiers() }

    /// Chez le vrai cabinet, la petite fenêtre envoie elle-même.
    private var cabinet: Colis.Voie {
        .cabinet(Colis.Porteur(porter: { [source] id, depot in _ = try await source.deposer(id, depot) }, finir: { travail in Task { await travail() } }))
    }

    /// Aucune question, ni dans la petite fenêtre, ni dans l'application : le cabinet trie.
    @Test func partagerNeDemandeRien() async throws {
        _ = await ouvrir()
        let c = await partager([("Releve decembre.pdf", "un"), ("Facture.pdf", "deux")])
        #expect(c.etat == .parti && c.pris == 2 && c.laisses.isEmpty && !c.annulable && notes.fermetures == 1)
        #expect(gardes.map(\.depot.societe) == ["pizza-soleil", "pizza-soleil"])
        let e = await ouvrir()
        #expect(e.attendent == 0)
        await e.rattraper()
        let papier = { (n: Int) in e.papiers.first { $0.id == "envoi-\(n)" } }
        await attendre { papier(1)?.etape == .rapprochee && papier(2)?.etape == .rapprochee }
        #expect(papier(1)?.nature == .releve && papier(2)?.nature == .facture && papier(2)?.origine == .partage)
        await e.charger()
        #expect(e.mois?.reste == 5 && e.lampe == nil && e.panneau == nil && gardes.isEmpty)
        let genres = await source.deposes.map(\.genre)
        #expect(genres == [.aTrier, .aTrier])
    }

    /// Personne n'est encore entré sur cet iPhone : le fichier attend, il n'est pas perdu.
    @Test func partagerAvantLePremierCode() async {
        let c = await partager([("Facture.pdf", "un")])
        #expect(c.etat == .explique && c.pris == 1 && c.laisses.isEmpty && notes.fermetures == 0)
        c.toucher()
        #expect(notes.fermetures == 1 && gardes.count == 1)
        let e = await ouvrir()
        await e.rattraper()
        let noms = await source.deposes.map(\.nom)
        #expect(noms == ["Facture.pdf"] && gardes.isEmpty)
    }

    @Test func partagerSansReseau() async {
        _ = await ouvrir()
        let c = await partager([("Facture.pdf", "un")], reseau: false)
        #expect(c.etat == .garde(reseau: false) && notes.fermetures == 1 && gardes.count == 1)
    }

    /// Tout part d'ici, sans attendre que l'application s'ouvre.
    @Test func partagerAvecLeVraiCabinet() async {
        _ = await ouvrir()
        let c = await partager([("Releve decembre.pdf", "un"), ("Facture.pdf", "deux")], par: cabinet)
        #expect(c.etat == .parti && c.recus == 2 && !c.annulable && gardes.isEmpty && notes.fermetures == 1)
        let noms = await source.deposes.map(\.nom)
        #expect(noms == ["Releve decembre.pdf", "Facture.pdf"])
    }

    /// Le cabinet ne répond pas : rien n'est perdu, et l'iPhone le renverra sans que personne ouvre l'application.
    @Test func partagerQuandLeCabinetNeRepondPas() async {
        _ = await ouvrir()
        await source.couper(true)
        let c = await partager([("Facture.pdf", "un")], par: cabinet)
        #expect(c.etat == .garde(reseau: true) && gardes.count == 1 && notes.fermetures == 1)
        let e = Espace(source: source, appareil: appareil, services: .demonstration, reserve: Reserve(dossier: dossier), porte: .confirmer, horloge: { midi })
        let encore = await e.envoyerSansOuvrir()
        #expect(!encore && gardes.count == 1)
        await source.couper(false)
        let fini = await e.envoyerSansOuvrir()
        #expect(fini && gardes.isEmpty && e.porte == .confirmer && e.accueil == nil)
        let deposes = await source.deposes.count
        #expect(deposes == 1)
    }

    /// La fenêtre dit pourquoi, et l'application n'essaiera pas de le renvoyer.
    @Test func partagerUnFichierQueLeCabinetRefuse() async {
        _ = await ouvrir()
        await source.refuser(.illisible)
        let c = await partager([("Photo.jpg", "un")], par: cabinet)
        #expect(c.etat == .explique && c.pris == 0 && c.laisses == [Colis.Laisse(nom: "Votre photo", raison: .illisible)] && gardes.isEmpty && notes.fermetures == 0)
    }

    @Test func partagerQuandLAccesEstFerme() async {
        let e = await ouvrir()
        await source.fermer()
        let c = await partager([("Facture.pdf", "un")], par: cabinet)
        #expect(c.etat == .explique && c.accesFerme && !c.annulable && gardes.isEmpty && notes.fermetures == 0)
        #expect(c.pourquoi?.suite == Textes.Acces.rouvrir(e.cabinet))
    }

    /// L'iPhone n'a pas prêté la clé à la petite fenêtre : l'application enverra.
    @Test func partagerSansLaCle() async {
        _ = await ouvrir()
        let c = await partager([("Facture.pdf", "un")], par: .application)
        #expect(c.etat == .garde(reseau: nil) && gardes.count == 1 && notes.fermetures == 1)
    }

    /// L'iPhone sépare la fenêtre de l'application : elle ne promet rien, ne garde rien, et dit par où passer.
    @Test func partagerQuandLaFenetreEstSeule() async {
        let c = await partager([("Facture.pdf", "un")], par: .seule)
        #expect(c.etat == .explique && c.pris == 0 && !c.annulable && gardes.isEmpty && notes.fermetures == 0)
        #expect(c.parole == Paroles.pasDIci && c.pourquoi?.titre == Textes.Partage.parLApplication)
    }

    /// Il annule pendant que ça part : l'envoi s'arrête, et rien ne reste.
    @Test func annulerPendantLEnvoi() async {
        _ = await ouvrir()
        let lent = Colis.Porteur(porter: { _, _ in try await Task.sleep(for: .seconds(60)) }, finir: { _ in })
        let c = Colis(reserve: Reserve(dossier: dossier), voie: .cabinet(lent), fige: true) { [notes] in notes.fermetures += 1 }
        await c.recevoir([{ Colis.Document(Data("un".utf8), nom: "Photo.jpg") }])
        let part = Task { await c.partir(reseau: true) }
        await attendre { c.roule }
        #expect(c.annulable)
        c.annuler()
        await part.value
        #expect(gardes.isEmpty && c.recus == 0 && notes.fermetures == 1)
    }

    /// Un fichier vide n'arrête pas les autres, et il se dit.
    @Test func unFichierQuiNePassePas() async {
        _ = await ouvrir()
        let seul = await partager([("Vide.pdf", "")])
        #expect(seul.etat == .explique && seul.pris == 0 && !seul.annulable && seul.laisses == [Colis.Laisse(nom: "Vide", raison: .vide)])
        let deux = await partager([("Vide.pdf", ""), ("Facture.pdf", "un")])
        #expect(deux.etat == .explique && deux.pris == 1 && deux.pages.map(\.nom) == ["Vide"] && gardes.count == 1)
        // L'autre application n'a rien donné.
        let rien = await partager([])
        #expect(rien.etat == .explique && rien.pris == 0 && rien.laisses.count == 1 && notes.fermetures == 0)
    }

    /// Il s'est trompé d'application : rien ne part.
    @Test func annulerUnPartage() async {
        _ = await ouvrir()
        let c = Colis(reserve: Reserve(dossier: dossier), fige: true) { [notes] in notes.fermetures += 1 }
        await c.recevoir([{ Colis.Document(Data("un".utf8), nom: "Photo.jpg") }])
        #expect(gardes.count == 1 && c.annulable)
        c.annuler()
        await c.partir(reseau: true)
        #expect(gardes.isEmpty && c.etat == .arrive && notes.fermetures == 1)
    }

    // MARK: Les messages

    @Test func unRaccourciOuvreLAppareilPhoto() async throws {
        let e = await ouvrir()
        e.toucher(.achats)
        e.prendre(.photo)
        #expect(e.vue == .photo && e.prise.but == .papier(nil))
        e.prendre(.question)
        #expect(e.vue == .pochette(.cabinet))
        e.prendre(.fichier)
        #expect(e.vue == .photo && e.selecteur == .fichiers)
        e.selecteur = nil
        // Un papier qui attend sa réponse passe d'abord.
        e.photographier(.papier("froid-1"))
        await prendre([try douteuse("froid-1", e)], e)
        e.prendre(.question)
        #expect(e.vue == .photo && e.prise.etape.demande)
    }

    /// Il touche un message : la porte d'abord, puis la ligne dont il parle.
    @Test func unMessageOuvreSaLigne() async {
        let e = await ouvrir(.confirmer)
        e.toucher(Avis(.reprendre, societe: "pizza-soleil", paiement: "froid-1"))
        #expect(e.porte == .confirmer && e.vue == .photo && e.ligne == nil)
        await e.entrer()
        // Il en manque deux chez Froid Express : elle est ouverte sur la page du fournisseur.
        #expect(e.vue == .pochette(.achats) && e.page == .fournisseur("froid express") && e.ligne == "froid-1" && e.lampe == nil)
        // La seule du four est ouverte dans la liste.
        e.toucher(Avis(.reprendre, societe: "pizza-soleil", paiement: "four-1"))
        #expect(e.vue == .pochette(.achats) && e.page == nil && e.ligne == "four-1")
        // La réponse de Claire est chez le cabinet.
        e.toucher(Avis(.reponse, societe: "pizza-soleil"))
        #expect(e.vue == .pochette(.cabinet))
        e.toucher(Avis(.manque, societe: "pizza-soleil", paiement: "releve-12"))
        #expect(e.vue == .pochette(.releves))
        e.toucher(Avis(.tva, societe: "pizza-soleil"))
        #expect(e.vue == .photo)
        e.toucher(Avis(.reponse, societe: "pizza-soleil"))
        // Une société qu'il n'a plus : rien ne bouge.
        e.toucher(Avis(.manque, societe: "ailleurs"))
        #expect(e.vue == .pochette(.cabinet) && e.touche == nil)
    }

    @Test func prendreEnPhotoDepuisLeMessage() async {
        let e = await ouvrir()
        e.toucher(.cabinet)
        e.toucher(Avis(.manque, societe: "pizza-soleil"), photo: true)
        #expect(e.vue == .photo && e.prise.but == .papier(nil))
        e.toucher(Avis(.reprendre, societe: "pizza-soleil", paiement: "froid-1"), photo: true)
        #expect(e.vue == .photo && e.vises == ["froid-1"])
    }

    /// Le message parle d'une autre de ses sociétés : elle s'ouvre d'abord.
    @Test func unMessageDeLAutreSociete() async {
        let e = await ouvrir()
        e.ouvrir(.sansVous, dans: .achats)
        e.toucher(Avis(.manque, societe: "snack-lune"))
        await attendre { e.societe?.id == "snack-lune" && e.touche == nil }
        #expect(e.vue == .photo && e.chemins.isEmpty)
    }

    @Test func unPapierEnMainPasseAvantLeMessage() async throws {
        let e = await ouvrir(), papier = try douteuse("froid-1", e)
        e.photographier(.papier("froid-1"))
        await prendre([papier], e)
        e.toucher(Avis(.reponse, societe: "pizza-soleil"))
        #expect(e.vue == .photo && e.prise.etape == .doute(papier.lecture, ["froid-1"]))
    }

    /// Il est dans l'application : elle se recharge, et l'iPhone n'affiche pas de bandeau.
    @Test func unMessagePendantQuIlRegarde() async {
        let e = await ouvrir()
        #expect(e.recevoir(Avis(.reponse, societe: "pizza-soleil")))
        await attendre { e.parole == Paroles.arrive(.reponse) }
        #expect(!e.recevoir(Avis(.reponse, societe: "snack-lune")))
        e.verrouiller()
        #expect(!e.recevoir(Avis(.reponse, societe: "pizza-soleil")))
    }

    /// Le cabinet garde l'adresse de l'iPhone : une fois, et seulement pour quelqu'un qu'il connaît.
    @Test func lAdresseNePartQuUneFois() async {
        let dehors = await ouvrir(.mail), a = AdresseIphone(jeton: "0a1b", essai: true)
        dehors.noterAdresse(a)
        let e = await ouvrir()
        e.noterAdresse(a)
        e.noterAdresse(a)
        await e.charger()
        while await source.iphones.isEmpty { await Task.yield() }
        let donnees = await source.iphones
        #expect(donnees == [a])
        // Apple l'a changée.
        let b = AdresseIphone(jeton: "2c3d", essai: true)
        e.noterAdresse(b)
        while await source.iphones.count < 2 { await Task.yield() }
        let toutes = await source.iphones
        #expect(toutes == [a, b])
    }

    /// Son premier papier est parti : on lui demande quand lui rappeler les autres. Une seule fois.
    @Test func leRappelSePropose() async throws {
        notes.permis = nil
        let e = await ouvrir()
        await prendre([try facture("froid-1", e)], e)
        #expect(e.panneau == nil)
        await attendre { e.panneau == .rappel }
        e.montrer(nil)
        await prendre([try facture("four-1", e)], e)
        try await Task.sleep(for: .seconds(4.4))
        #expect(e.panneau == nil && Reserve(dossier: dossier).rappelPropose)
    }

    /// L'iPhone bloque les messages : l'application le dit, et repose le rappel dès qu'il les autorise.
    @Test func lIphoneBloqueLesMessages() async {
        notes.permis = false
        let e = await ouvrir()
        await e.lirePermis()
        #expect(e.rappelEcrit == Textes.Rappels.bloque)
        notes.permis = true
        await e.rafraichir()
        await e.taches[.rappel]?.value
        #expect(e.rappelEcrit == Textes.Rappels.nom(.lundi) && notes.rappels == ["lundi 7 false", "lundi 7 false"])
    }

    /// Un rappel passé se repose quand il revient, même si rien n'a changé.
    @Test func leRappelSeReposeAuRetour() async {
        let e = await ouvrir()
        e.sortir()
        e.rentrer()
        await e.taches[.rappel]?.value
        #expect(notes.rappels == ["lundi 7 false", "lundi 7 false"])
    }

    @Test func leRappelSuitCeQuiManque() async throws {
        let e = await ouvrir()
        await prendre([try facture("froid-1", e)], e)
        e.garderRappel(.dimanche)
        await e.fermerAcces(partout: true)
        await e.taches[.rappel]?.value
        #expect(notes.rappels == ["lundi 7 false", "lundi 6 false", "dimanche 6 true", "jamais 0 false"])
        #expect(e.mois == nil && e.accueil == nil && gardes.isEmpty)
    }
}

/// Le 13 janvier 2027, à 14 h 02.
private let midi = Moment(jour: Jour(annee: 2027, mois: 1, jour: 13)!, heure: 14, minute: 2)

@MainActor private final class Notes {
    /// Les pages ouvertes dans l'application.
    var pages: [URL] = []
    var rappels: [String] = []
    var permis: Bool? = true
    var lues: [String] = []
    /// Combien de fois la petite fenêtre s'est fermée.
    var fermetures = 0
}

/// Peu importe ce qu'il y a dedans : on regarde s'il reste quelque chose.
private nonisolated struct Vide: Decodable {}

private struct Inattendu: Error, CustomStringConvertible {
    let description: String
    @MainActor init(_ e: Espace) { description = "\(e.prise.etape)" }
}
