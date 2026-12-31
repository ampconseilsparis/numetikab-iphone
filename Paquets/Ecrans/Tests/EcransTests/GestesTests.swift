import Demonstration
@testable import Ecrans
import Foundation
import Noyau
import Observation
import PDFKit
import Testing
import UIKit

/// Les gestes du client, sans écran : ce qu'il donne n'est jamais perdu, et rien ne s'annonce trop tôt.
@MainActor @Suite(.timeLimit(.minutes(2)))
struct GestesTests {
    private let source: SourceDEssai
    private let appareil = AppareilDEssai()
    private let notes = Notes()
    private let dossier = FileManager.default.temporaryDirectory.appending(path: "gestes-" + UUID().uuidString)

    init() throws { source = try SourceDEssai() }

    /// L'application s'ouvre. Deux ouvertures de suite partagent ce qui est gardé sur l'iPhone.
    private func ouvrir(_ porte: Porte = .ouverte) async -> Espace {
        var services = Services.demonstration
        services.rappeler = { [notes] p, choisi in notes.rappels.append("\(p.rappel) \(p.manquent) \(choisi)") }
        services.permis = { [notes] in notes.permis }
        services.ouvrir = { [notes] in notes.pages.append($0) }
        let e = Espace(source: source, appareil: appareil, services: services, reserve: Reserve(dossier: dossier), porte: porte, horloge: { midi })
        e.relireReserve()
        await e.charger()
        return e
    }

    /// La facture de ce paiement, telle que l'iPhone la lirait.
    private func facture(_ paiement: Paiement.ID, _ e: Espace) throws -> Cliche {
        let (f, p) = try #require(e.fournisseur(de: paiement))
        return Cliche(fichier: Data(paiement.utf8), lecture: Lecture(nature: f.nature, fournisseur: f.nom, jour: p.jour, montant: p.montant))
    }

    /// Une facture se fait en quatre réponses. Tant qu'elle n'est pas complète, rien ne part, et rien ne se perd.
    @Test func faireUneFacture() async throws {
        let e = await ouvrir()
        e.onglet = .argent
        e.ouvrir(.facture)
        e.facture.objet = "Buffet"
        e.facture.montant = Montant(euros: 330)
        #expect(e.facturePrete == nil)
        e.envoyerFacture()
        #expect(e.facture.objet == "Buffet" && e.argent?.aEncaisser.count == 1)
        e.facture.nouveau = true
        e.facture.nom = "Studio Neuf "
        e.facture.mail = "bonjour"
        #expect(e.facturePrete == nil && e.mailIncomplet)
        // Sans adresse, elle peut partir : le cabinet la demandera.
        e.facture.mail = " "
        #expect(e.facturePrete != nil && e.facturePrete?.client.mail == nil && !e.mailIncomplet)
        e.facture.mail = "bonjour@exemple.fr"
        e.envoyerFacture()
        // Demandée, pas encore faite : personne ne la doit.
        #expect(e.argent?.factures?.first?.client == "Studio Neuf" && e.argent?.aEncaisser.count == 1)
        #expect(e.page == nil && e.facture.objet.isEmpty && e.parole == Paroles.factureDemandee(e.collaborateur))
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

    private func photo(_ but: Prise.But, _ devant: [Cliche], _ e: Espace) async {
        appareil.devant = devant
        // Plusieurs papiers posés côte à côte : une seule photo.
        appareil.ensemble = true
        e.photographier(but)
        await e.declencher()
        await envoyer(e)
        appareil.ensemble = false
    }

    private func envoyer(_ e: Espace) async {
        await attendre { e.lectures.isEmpty }
        if e.prise.ouverte { await e.terminer() }
        await attendre { e.prise.etape != .lit }
    }

    private func attendre(_ fini: () -> Bool) async {
        while !fini(), !Task.isCancelled { await Task.yield() }
    }

    // MARK: L'écran suit

    /// SwiftUI redessine parfois une vue au moment où il la prévient : elle doit déjà lire la nouvelle valeur.
    @Test func uneVuePrevenueLitLaNouvelleValeur() async {
        let e = await ouvrir()
        withObservationTracking { _ = e.lampe } onChange: { [notes] in
            MainActor.assumeIsolated { notes.lues.append("\(e.lampe == .prise)") }
        }
        e.lampe = .prise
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
        await photo(.papier(nil), [try facture("froid-1", e)], e)
        #expect(e.prise.etape == .garde(1))
        #expect(e.mois?.reste == 6 && e.mois?.enRoute == 1 && e.mois?.recus == 29)

        // L'application s'est fermée. Rouverte avec le réseau, elle l'envoie toute seule.
        let encore = await ouvrir()
        #expect(encore.mois?.enRoute == 1)
        await encore.rattraper()
        let deposes = await source.deposes.map(\.paiement)
        #expect(deposes == ["froid-1"])
        #expect(encore.mois?.enRoute == 0 && encore.mois?.recus == 30)
        #expect(Reserve(dossier: dossier).papiers().isEmpty)
    }

    @Test func leCabinetNeRepondPas() async throws {
        let e = await ouvrir()
        await source.couper(true)
        await photo(.papier(nil), [try facture("four-1", e)], e)
        #expect(e.prise.etape == .garde(1) && e.attendent == 1)

        await source.couper(false)
        e.file.reprendre()
        await e.rattraper()
        #expect(e.attendent == 0 && e.mois?.reste == 6 && e.mois?.enRoute == 0)
    }

    @Test func fermerPendantLaLecture() async throws {
        let e = await ouvrir()
        appareil.lent = true
        appareil.devant = [try facture("froid-1", e)]
        e.photographier(.papier(nil))
        let photo = Task { await e.declencher() }
        await attendre { appareil.enLecture }
        e.eteindre()
        appareil.rendre()
        await photo.value
        let deposes = await source.deposes
        #expect(deposes.isEmpty)
        #expect(e.lampe == nil && e.mois?.reste == 7)
        // Elle n'est pas perdue non plus : elle revient quand il rouvre l'appareil.
        await attendre { e.lectures.isEmpty }
        #expect(e.prise.pile.count == 1)
    }

    /// « Je ne l'ai pas », puis il se ravise : il le retrouve dans « Déjà là », et peut changer.
    @Test func ilRetrouveCeQuIlADit() async throws {
        let e = await ouvrir()
        await e.expliquer("froid-1", .personnelle)
        #expect(e.mois?.reste == 6)
        e.ouvrir(.dejaLa)
        let dit = try #require(e.mois?.sansPapier.first)
        #expect(dit.id == "froid-1" && dit.motif == .personnelle)
        e.ouvrir(.fournisseur(dit.fournisseur.id))
        #expect(e.fournisseur(dit.fournisseur.id)?.paiements.contains { $0.id == "froid-1" } == true)
        e.changer("froid-1")
        #expect(e.mois?.reste == 7 && e.mois?.sansPapier.isEmpty == true)
        e.revenir()
        #expect(e.page == .dejaLa)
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
        #expect(e.nonLus == 1 && !e.decouvre && e.parole == Paroles.arrive(.reponse))

        // Il va la lire : le cabinet le sait.
        e.onglet = .questions
        #expect(e.decouvre)
        e.voirReponses()
        #expect(e.nonLus == 0)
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

    /// Le cabinet ne suit ni l'argent ni l'équipe de cette société : ces rubriques ne se montrent pas.
    @Test func lesRubriquesSuiventLeCabinet() async throws {
        let e = await ouvrir()
        #expect(e.rubriques.count == 5)
        e.onglet = .equipe
        e.changerSociete(try #require(e.accueil?.societes.last))
        await attendre { e.etat == .pret }
        #expect(e.rubriques == [.factures, .documents, .questions] && e.onglet == .factures)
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

    @Test func unIllisibleNArretePasLesAutres() async throws {
        let e = await ouvrir()
        await photo(.papier(nil), [Cliche(lecture: Lecture(nature: .facture), refus: .illisible), try facture("froid-1", e)], e)
        guard case .lus(let ids) = e.prise.etape else { throw Inattendu(e) }
        #expect(ids.count == 1 && e.prise.refaire == 1 && e.mois?.reste == 6)
        #expect(e.parole == Paroles.presque(1))
    }

    @Test func leCabinetNArrivePasALeLire() async throws {
        let e = await ouvrir()
        await source.refuser(.illisible)
        await photo(.papier(nil), [try facture("froid-1", e)], e)
        #expect(e.prise.etape == .refus(.illisible))
        // Sa ligne est revenue dans la liste.
        #expect(e.mois?.reste == 7 && e.mois?.enRoute == 0)
    }

    @Test func leMemePapierDeuxFois() async throws {
        let e = await ouvrir(), papier = try facture("froid-1", e)
        await photo(.papier(nil), [papier], e)
        await photo(.papier(nil), [papier], e)
        #expect(e.prise.etape == .deja)
        let deposes = await source.deposes.count
        #expect(deposes == 1 && e.mois?.reste == 6)
    }

    @Test func unTicketDeCarteToucheDeuxFoisNePartQuUneFois() async throws {
        let e = await ouvrir()
        var papier = try facture("froid-1", e)
        papier.lecture.nature = .ticketCarte
        let ticket = papier.lecture
        await photo(.papier("froid-1"), [papier], e)
        #expect(e.prise.etape == .carte(ticket, force: false))
        e.avertir(ticket)
        let premier = Task { await e.accepterTicket(ticket) }, second = Task { await e.accepterTicket(ticket) }
        await premier.value
        await second.value
        let deposes = await source.deposes.count
        #expect(deposes == 1)
        // Il prouve le paiement, pas l'achat : la dépense reste, sans sa facture.
        #expect(e.mois?.expliques == 1 && e.mois?.recus == 29)
    }

    @Test func uneFactureSurDixSept() async {
        let e = await ouvrir()
        let mars = Lecture(nature: .facture, fournisseur: "Primeurs Lacroix", jour: Jour(annee: 2026, mois: 3, jour: 8), montant: Montant(centimes: 21_460))
        await photo(.geste("primeurs"), [Cliche(fichier: Data("mars".utf8), lecture: mars)], e)
        #expect(e.prise.etape == .bonne(mars) && e.parole == Paroles.encore(16))
        #expect(e.geste("primeurs")?.recus == 1 && e.geste("primeurs")?.etat == nil && e.aPrendreEncore == 16)
    }

    // MARK: La photo part toute seule

    @Test func laPhotoPartTouteSeuleUneSeuleFois() async {
        let e = await ouvrir()
        let page = Cliche(fichier: Data("froid".utf8), lecture: Lecture(nature: .facture, fournisseur: "Froid Express", jour: Jour(annee: 2026, mois: 12, jour: 12), montant: Montant(centimes: 28_417)))
        appareil.seul = true
        appareil.devant = [page, page]
        e.photographier(.papier(nil))
        await attendre { e.prise.compte }
        #expect(e.parole == Paroles.vois(2, seul: true))
        await attendre { e.prise.pile.count == 1 && e.prise.etape == .net }
        // Le même papier est encore devant lui : l'anneau ne repart pas.
        #expect(!e.prise.compte)
        e.eteindre()
    }

    @Test func laMemePageNeComptePasDeuxFois() async {
        let e = await ouvrir()
        let lignes = ["Froid Express", "Facture du 12 décembre 2026", "Entretien de la vitrine", "TVA 47,36", "Total 284,17"]
        let lecture = Lecture(nature: .facture, fournisseur: "Froid Express", jour: Jour(annee: 2026, mois: 12, jour: 12), montant: Montant(centimes: 28_417))
        let page = Cliche(fichier: Data("une".utf8), lecture: lecture, lignes: lignes), encore = Cliche(fichier: Data("deux".utf8), lecture: lecture, lignes: lignes)
        e.photographier(.papier(nil))
        await enchainer([page, encore], e)
        await attendre { e.lectures.isEmpty }
        #expect(e.prise.pile.count == 1 && e.prise.papiers == 1 && e.parole == Paroles.dejaRecue)
        e.eteindre()
    }

    @Test func unRaccourciOuvreLAppareilPhoto() async {
        let e = await ouvrir()
        e.prendre(.photo)
        #expect(e.lampe == .prise && e.prise.but == .papier(nil))
        // Une photo en main passe d'abord : le raccourci ne l'efface pas.
        await enchainer([Cliche(fichier: Data("une".utf8), lecture: Lecture(nature: .facture, fournisseur: "Froid Express"))], e)
        e.prendre(.question)
        #expect(e.lampe == .prise && e.prise.pile.count == 1)
        e.eteindre()
        e.prendre(.question)
        #expect(e.onglet == .questions && e.lampe == nil)
    }

    // MARK: Le relevé et le ticket Z du mois

    /// Le ticket Z d'un soir de décembre. Il porte le nom du client, jamais celui de la caisse.
    private func soir(_ jour: Int) -> Cliche {
        Cliche(fichier: Data("soir \(jour)".utf8), lecture: Lecture(
            nature: .ticketZ, fournisseur: "Pizza Soleil", jour: Jour(annee: 2026, mois: 12, jour: jour), montant: Montant(centimes: 120_000 + jour)
        ))
    }

    @Test func leReleveDUnAutreMoisPeutPartirQuandMeme() async throws {
        let e = await ouvrir()
        let novembre = Lecture(nature: .releve, fournisseur: "Banque des Lilas", debut: Jour(annee: 2026, mois: 11, jour: 1), jour: Jour(annee: 2026, mois: 11, jour: 30))
        e.photographier(.papier("releve-12"))
        await enchainer([Cliche(fichier: Data("novembre".utf8), lecture: novembre)], e)
        // Un relevé est seul dans son mois : après la première page, il n'y a que la suivante, ou « Envoyer ».
        #expect(!e.aChoisir && e.laSuite && e.pageSuivante == 2)
        await e.terminer()
        #expect(e.prise.etape == .autreMois(novembre, "releve-12") && e.mois?.reste == 7)
        await e.trancher("releve-12")
        let deposes = await source.deposes.map(\.paiement)
        #expect(deposes == ["releve-12"] && e.mois?.reste == 6)
    }

    @Test func lesTicketsDeChaqueSoirVontSurLeMemeMois() async throws {
        let e = await ouvrir()
        await photo(.papier("caisse-12"), [soir(5)], e)
        #expect(e.prise.etape == .partiel(soir(5).lecture, "caisse-12"))
        await e.trancher("caisse-12")
        #expect(e.mois?.reste == 6 && e.neufs == 1 && e.enMorceaux != nil)
        // Le suivant ne se discute plus.
        appareil.devant = [soir(6)]
        e.suivante()
        await e.declencher()
        await envoyer(e)
        let deposes = await source.deposes.map(\.paiement)
        #expect(deposes == ["caisse-12", "caisse-12"] && e.mois?.reste == 6 && e.neufs == 0)
    }

    @Test func seulementUnTicketParJour() async throws {
        let e = await ouvrir()
        await e.expliquer("caisse-12", .tousLesJours)
        #expect(e.lampe == .prise && e.prise.parJour && e.mois?.reste == 7)
        await enchainer([soir(5), soir(6), soir(7)], e)
        #expect(!e.aChoisir && e.prise.papiers == 3)
        await e.terminer()
        guard case .lus(let ids) = e.prise.etape else { throw Inattendu(e) }
        #expect(ids.count == 3 && e.neufs == 1 && e.mois?.reste == 6)
    }

    /// Le robot lui montre où, et la ligne attend toujours son papier.
    @Test func ouLeTrouverNeFermeRien() async throws {
        let e = await ouvrir(), avant = e.messages.count
        let banque = try #require(e.mois?.duMois.first { $0.nature == .releve })
        // Le relevé est obligatoire : aucune réponse ne le remplace.
        #expect(Motif.proposes(pour: .releve).isEmpty)
        await e.montrerOu(banque.manquants.first?.jour, banque)
        #expect(e.onglet == .questions && e.messages.count == avant + 2 && e.mois?.reste == 7)
        let reponses = await source.reponses.count
        #expect(reponses == 0)
    }

    // MARK: Plusieurs pages, et des factures à la suite

    /// Une page d'une facture de trois. Son total n'est que sur la dernière.
    private func page(_ n: Int, sur: Int = 3, _ e: Espace) throws -> Cliche {
        var c = try facture("froid-1", e)
        c.fichier = UIGraphicsImageRenderer(size: CGSize(width: 60, height: 85)).jpegData(withCompressionQuality: 0.8) { dessin in
            UIColor(white: 1 - CGFloat(n) / 10, alpha: 1).setFill()
            dessin.fill(CGRect(x: 0, y: 0, width: 60, height: 85))
        }
        c.lignes = n == 1 ? ["Froid Express", "Facture du 12 décembre 2026", "Page 1 sur \(sur)"] : ["Page \(n) sur \(sur)"] + (n == sur ? ["Total TTC 284,17 €"] : [])
        c.lecture = Lecture(lignes: c.lignes, connus: ["Froid Express"])
        return c
    }

    private func enchainer(_ photos: [Cliche], _ e: Espace) async {
        appareil.devant = photos
        for _ in photos { await e.declencher() }
        await attendre { e.lectures.isEmpty }
    }

    /// Il en prend une. Elle dit « Page 1 sur 3 » : le robot demande les autres, puis une seule facture part.
    @Test func troisPagesUneSeuleFacture() async throws {
        let e = await ouvrir()
        e.photographier(.papier(nil))
        await enchainer([try page(1, e)], e)
        #expect(e.reste == .page(2, sur: 3) && e.aChoisir && e.laSuite && e.pageSuivante == 2)
        await enchainer([try page(2, e), try page(3, e)], e)
        // Elle est entière : la prochaine photo sera une autre facture.
        #expect(e.reste == .complet && !e.laSuite && e.prise.papiers == 1)
        await e.terminer()
        guard case .lus(let ids) = e.prise.etape else { throw Inattendu(e) }
        let deposes = await source.deposes, seul = try #require(deposes.first)
        #expect(ids.count == 1 && deposes.count == 1 && seul.paiement == "froid-1" && e.mois?.reste == 6)
        #expect(seul.lecture.montant == Montant(centimes: 28_417) && seul.lecture.fournisseur == "Froid Express")
        #expect(PDFDocument(data: seul.fichier)?.pageCount == 3)
    }

    /// Une facture d'une page, une de trois, une autre d'une page : trois factures, sans rien toucher d'autre que le déclencheur.
    @Test func plusieursFacturesDePlusieursPages() async throws {
        let e = await ouvrir()
        e.photographier(.papier(nil))
        for papier in [try facture("primeurs-1", e), try page(1, e), try page(2, e), try page(3, e), try facture("primeurs-2", e)] { await enchainer([papier], e) }
        #expect(e.prise.tas.map(\.count) == [1, 3, 1] && e.prise.papiers == 3)
        await e.terminer()
        let deposes = await source.deposes
        #expect(deposes.map(\.paiement) == ["primeurs-1", "froid-1", "primeurs-2"] && e.mois?.reste == 4)
        #expect(PDFDocument(data: deposes[1].fichier)?.pageCount == 3)
    }

    /// Le cabinet demande une carte grise : ses photos sont ses pages, et rien de ce qu'elles portent ne la fait prendre pour autre chose.
    @Test(arguments: [false, true]) func unDocumentDemande(ferme: Bool) async throws {
        let e = await ouvrir()
        let f = try Contrat.lire(Fournisseur.self, Data(#"{"id": "document-carte-grise", "nom": "Carte grise", "nature": "document", "ou": "", "paiements": [{"id": "carte-grise"}]}"#.utf8))
        e.base.mois?.fournisseurs.append(f)
        e.base.mois?.attendus += 1
        e.recalculer()
        #expect(e.mois?.reste == 8 && e.mois?.documents.map(\.id) == [f.id] && !e.sujet.connus.contains(f.nom))
        e.ouvrir(.fournisseur(f.id))
        e.photographier(.papier("carte-grise"))
        // « À conserver » ressemble à un ticket de carte, et le montant à celui d'une facture.
        var recto = try page(1, e), verso = try page(2, e)
        (recto.lignes, recto.lecture) = (["À conserver"], Lecture(nature: .ticketCarte, fournisseur: "Froid Express", montant: Montant(centimes: 28_417)))
        (verso.lignes, verso.lecture) = (["Froid Express", "Facture 12"], Lecture(nature: .facture, fournisseur: "Froid Express", montant: Montant(centimes: 28_417), numero: "12"))
        await enchainer([recto], e)
        #expect(e.prise.ouverte && !e.aChoisir && e.laSuite && e.reste == .rien && e.parole == Paroles.pages(.rien, prises: 1, lit: false, floue: false))
        if ferme {
            // Il referme pendant que la deuxième se lit encore.
            appareil.lent = true
            appareil.devant = [verso]
            await e.declencher()
            let fin = Task { await e.terminer() }
            await attendre { appareil.enLecture && e.prise.etape == .lit }
            e.eteindre()
            appareil.rendre()
            await fin.value
            await attendre { e.file.enAttente == 0 }
        } else {
            await enchainer([verso], e)
            #expect(e.prise.papiers == 1 && e.prise.pile.count == 2)
            await e.terminer()
            guard case .lus(let ids) = e.prise.etape, ids.count == 1 else { throw Inattendu(e) }
            #expect(e.parole == Paroles.documentRecu)
        }
        let deposes = await source.deposes, seul = try #require(deposes.first)
        #expect(deposes.count == 1 && seul.paiement == "carte-grise" && PDFDocument(data: seul.fichier)?.pageCount == 2)
        #expect(seul.lecture.nature == .document && seul.lecture.fournisseur == f.nom && seul.lecture.montant == nil && seul.lecture.jour == nil)
        #expect(e.mois?.reste == 7 && e.mois?.documents.isEmpty == true && e.fournisseur(f.id)?.paiements.first?.estRecu == true)
    }

    /// Rien n'est écrit sur la feuille : il touche « Page 2 », et le robot le suit.
    @Test func ilDitQueCEstLaPageDeux() async throws {
        let e = await ouvrir()
        e.photographier(.papier(nil))
        await enchainer([try facture("froid-1", e)], e)
        #expect(!e.laSuite)
        e.annoncer(suite: true)
        #expect(e.laSuite && e.parole == Paroles.montrez(page: 2))
        var dos = try page(2, e)
        dos.lecture = Lecture(nature: .facture)
        await enchainer([dos], e)
        #expect(e.prise.tas.map(\.count) == [2] && !e.laSuite)
        // Et l'inverse : la page 1 en annonce trois, mais il n'a que celle-là.
        await enchainer([try page(1, e)], e)
        #expect(e.laSuite)
        e.annoncer(suite: false)
        await enchainer([try facture("primeurs-1", e)], e)
        #expect(e.prise.tas.map(\.count) == [2, 1, 1])
        e.tenirPile()
        e.effacerDerniere()
        #expect(e.prise.tas.map(\.count) == [2, 1] && e.parole == Paroles.enMain(2))
    }

    /// Il va plus vite que la lecture : la page 2 retrouve sa facture toute seule.
    @Test func plusViteQueLaLecture() async throws {
        let e = await ouvrir()
        e.photographier(.papier(nil))
        appareil.lent = true
        appareil.devant = [try page(1, e), try page(2, e)]
        await e.declencher()
        await attendre { appareil.enLecture }
        let retenue = appareil.retenir()
        await e.declencher()
        await attendre { appareil.enLecture }
        #expect(e.prise.papiers == 2)
        retenue()
        await attendre { e.lectures.count == 1 }
        appareil.rendre()
        await attendre { e.lectures.isEmpty }
        #expect(e.prise.tas.map(\.count) == [2] && e.pageSuivante == 3)
    }

    /// Prises dans le désordre, dont une deux fois : le cabinet les reçoit dans l'ordre.
    @Test func lesPagesSeRangent() async throws {
        let e = await ouvrir(), pages = [try page(2, e), try page(1, e), try page(3, e), try page(1, e)]
        #expect(Assemblage.ranger(pages).map(\.lecture.folio.numero) == [1, 2, 3])
        var muette = pages[0]
        muette.lecture.folio = Folio()
        #expect(Assemblage.ranger([pages[2], muette]) == [pages[2], muette])
    }

    @Test func uneRafalePartDUnCoup() async throws {
        let e = await ouvrir()
        e.photographier(.papier(nil))
        await enchainer([try facture("primeurs-1", e), try facture("primeurs-2", e), try facture("froid-1", e)], e)
        let avant = await source.deposes.count
        #expect(avant == 0 && e.prise.pile.count == 3 && e.declics == 3 && e.mois?.reste == 7)
        await e.terminer()
        guard case .lus(let ids) = e.prise.etape else { throw Inattendu(e) }
        let deposes = await source.deposes.map(\.paiement)
        #expect(ids.count == 3 && deposes == ["primeurs-1", "primeurs-2", "froid-1"] && e.mois?.reste == 4)
        #expect(Reserve(dossier: dossier).piles(Vide.self).isEmpty)
    }

    /// Une floue au milieu : on le dit tout de suite, et les autres ne l'attendent pas.
    @Test func uneFloueDansLaRafale() async throws {
        let e = await ouvrir()
        e.photographier(.papier(nil))
        var floue = try facture("primeurs-1", e)
        floue.refus = .illisible
        await enchainer([floue, try facture("froid-1", e)], e)
        #expect(e.prise.pile.count == 1 && e.ratees == 1)
        await e.terminer()
        let deposes = await source.deposes.map(\.paiement)
        #expect(deposes == ["froid-1"] && e.mois?.reste == 6)
    }

    /// Il touche « Terminer » alors que la dernière se lit encore, puis il ferme : tout part quand même.
    @Test func terminerPuisFermer() async throws {
        let e = await ouvrir()
        e.photographier(.papier(nil))
        appareil.lent = true
        appareil.devant = [try facture("froid-1", e)]
        await e.declencher()
        let fin = Task { await e.terminer() }
        await attendre { appareil.enLecture && e.prise.etape == .lit }
        e.eteindre()
        appareil.rendre()
        await fin.value
        await attendre { e.file.enAttente == 0 }
        let deposes = await source.deposes.map(\.paiement)
        #expect(deposes == ["froid-1"] && e.lampe == nil && e.mois?.reste == 6)
    }

    /// La croix ne jette rien. Et si l'application se ferme là, les photos sont encore là en la rouvrant.
    @Test func laCroixGardeLesPhotos() async throws {
        let e = await ouvrir()
        e.photographier(.papier(nil))
        await enchainer([try facture("froid-1", e), try facture("primeurs-1", e)], e)
        e.quitter()
        #expect(e.lampe == .prise && e.prise.etape == .enMain && e.parole == Paroles.enMain(2))
        e.quitter()
        #expect(e.lampe == nil)

        let encore = await ouvrir()
        encore.photographier(.courrier)
        #expect(encore.prise.etape == .enMain && encore.prise.pile.count == 2 && encore.prise.but == .papier(nil))
        await encore.terminer()
        let deposes = await source.deposes.count
        #expect(deposes == 2 && encore.mois?.reste == 5)
        #expect(Reserve(dossier: dossier).piles(Vide.self).isEmpty)
    }

    @Test func effacerLesPhotos() async throws {
        let e = await ouvrir()
        e.photographier(.papier(nil))
        await enchainer([try facture("froid-1", e)], e)
        e.tenirPile()
        e.effacerPile()
        #expect(e.lampe == nil && Reserve(dossier: dossier).piles(Vide.self).isEmpty)
        e.photographier(.papier(nil))
        #expect(e.prise.pile.isEmpty && e.prise.etape == .vise)
    }

    // MARK: Chacun chez soi

    @Test func changerDeSocieteNeMelangeRien() async throws {
        let e = await ouvrir(), autre = try #require(e.accueil?.societes.last)
        e.changerReseau(false)
        await photo(.papier(nil), [try facture("froid-1", e)], e)
        e.changerReseau(true)
        e.changerSociete(autre)
        #expect(e.mois == nil && e.papiers.isEmpty && e.lampe == nil && e.etat == .ouvre)
        await attendre { e.etat == .pret && e.file.enAttente == 0 }
        #expect(e.societe?.id == autre.id && e.mois == nil && e.papiers.isEmpty)
        // La facture est arrivée chez la première.
        let deposes = await source.deposes.map(\.societe)
        #expect(deposes == ["pizza-soleil"])
    }

    @Test func leDoutePasseParLeVerrou() async throws {
        let e = await ouvrir()
        var papier = try facture("froid-1", e)
        papier.lecture.montant = Montant(centimes: 99_999)
        await photo(.papier("froid-1"), [papier], e)
        #expect(e.prise.etape == .doute(papier.lecture, ["froid-1"]))
        e.verrouiller()
        #expect(e.porte == .confirmer && e.lampe == .prise)
        await e.entrer()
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

    /// Il touche un message : la porte d'abord, puis la ligne dont il parle.
    @Test func unMessageOuvreSaLigne() async {
        let e = await ouvrir(.confirmer)
        e.toucher(Avis(.reprendre, societe: "pizza-soleil", paiement: "froid-1"))
        #expect(e.porte == .confirmer && e.page == nil)
        await e.entrer()
        #expect(e.onglet == .factures && e.page == .fournisseur("froid") && e.lampe == nil)
        // La réponse de Claire est de son côté.
        e.toucher(Avis(.reponse, societe: "pizza-soleil"))
        #expect(e.onglet == .questions)
        // Sa TVA part demain : son montant est dans l'argent.
        e.toucher(Avis(.tva, societe: "pizza-soleil"))
        #expect(e.onglet == .argent)
        e.toucher(Avis(.reponse, societe: "pizza-soleil"))
        // Une société qu'il n'a plus : rien ne bouge.
        e.toucher(Avis(.manque, societe: "ailleurs"))
        #expect(e.onglet == .questions && e.touche == nil)
    }

    @Test func prendreEnPhotoDepuisLeMessage() async {
        let e = await ouvrir()
        e.toucher(Avis(.manque, societe: "pizza-soleil"), photo: true)
        #expect(e.lampe == .prise && e.prise.but == .papier(nil))
    }

    /// Le message parle d'une autre de ses sociétés : elle s'ouvre d'abord.
    @Test func unMessageDeLAutreSociete() async {
        let e = await ouvrir()
        e.ouvrir(.sansVous)
        e.toucher(Avis(.manque, societe: "snack-lune"))
        await attendre { e.societe?.id == "snack-lune" && e.touche == nil }
        #expect(e.onglet == .factures && e.page == nil)
    }

    @Test func unPapierEnMainPasseAvantLeMessage() async throws {
        let e = await ouvrir()
        var papier = try facture("froid-1", e)
        papier.lecture.montant = Montant(centimes: 99_999)
        await photo(.papier("froid-1"), [papier], e)
        e.toucher(Avis(.reponse, societe: "pizza-soleil"))
        #expect(e.lampe == .prise && e.prise.etape == .doute(papier.lecture, ["froid-1"]) && e.onglet == .factures)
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
        await photo(.papier(nil), [try facture("froid-1", e)], e)
        e.terminerGeste()
        await attendre { e.panneau == .rappel }
        e.montrer(nil)
        await photo(.papier(nil), [try facture("four-1", e)], e)
        e.terminerGeste()
        try await Task.sleep(for: .seconds(1.6))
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
        await photo(.papier(nil), [try facture("froid-1", e)], e)
        e.garderRappel(.dimanche)
        await e.fermerAcces(partout: true)
        await e.taches[.rappel]?.value
        #expect(notes.rappels == ["lundi 7 false", "lundi 6 false", "dimanche 6 true", "jamais 0 false"])
        #expect(e.mois == nil && e.accueil == nil && Reserve(dossier: dossier).papiers().isEmpty)
    }
}

/// Le 13 janvier 2027, à 14 h 02.
private let midi = Moment(jour: Jour(annee: 2027, mois: 1, jour: 13)!, heure: 14, minute: 2)

@MainActor private final class Notes {
    /// Les pages ouvertes dans l\'application.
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
