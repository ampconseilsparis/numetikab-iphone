import Noyau
import SwiftUI

/// L'appareil photo de la société d'exemple : il voit toujours le bon papier, sauf la fois où c'est un ticket de carte.
public final class AppareilExemple: Appareil {
    /// Ce que le client aurait devant lui.
    public struct Pile {
        public var papiers: [Paiement.ID: Lecture]
        public var ticketCarte: Lecture
        public var factureRetrouvee: Lecture
        public var courrier: Courrier
        public var stock: Montant
        /// Ceux qui tiennent sur plusieurs feuilles.
        public var pages: [Paiement.ID: Int]

        public init(papiers: [Paiement.ID: Lecture], ticketCarte: Lecture, factureRetrouvee: Lecture, courrier: Courrier, stock: Montant, pages: [Paiement.ID: Int] = [:]) {
            self.papiers = papiers
            self.ticketCarte = ticketCarte
            self.factureRetrouvee = factureRetrouvee
            self.courrier = courrier
            self.stock = stock
            self.pages = pages
        }
    }

    private let pile: Pile
    /// Tout de suite net : pour photographier un écran.
    private let vite: Bool
    /// Pour montrer ce que dit l'application quand l'appareil photo est coupé, ou qu'une photo ne se lit pas.
    var coupe = false
    var flou = false
    /// Et ce qu'elle dit d'un relevé du mois d'avant, ou du ticket Z d'un seul soir.
    enum Erreur { case autreMois, unSoir }
    var erreur: Erreur?
    private var pris: Feuillet?

    public init(_ pile: Pile, vite: Bool = false) {
        self.pile = pile
        self.vite = vite
    }

    public func ouvrir() async -> Bool { !coupe }
    public func fermer() {}

    public func voir(_ sujet: Sujet) -> AsyncStream<Int> {
        // Quand il enchaîne, le papier suivant est déjà dans sa main.
        let delai = vite ? 0 : sujet.rang > 0 ? 0.6 : 1.0
        return AsyncStream { sortie in
            let tache = Task {
                sortie.yield(0)
                try? await Task.sleep(for: .seconds(delai))
                if !Task.isCancelled { sortie.yield(1) }
                sortie.finish()
            }
            sortie.onTermination = { _ in tache.cancel() }
        }
    }

    public func prendre(_ sujet: Sujet) async -> [Cliche] {
        let l = devant(sujet)
        pris = feuillet(sujet)
        // Un ticket de carte ne part pas au cabinet, une première page attend les autres : le temps de lire se passe ici.
        if !vite, l.nature == .ticketCarte || l.folio.suite { try? await Task.sleep(for: .seconds(1.1)) }
        return [Cliche(lecture: l, refus: flou ? .illisible : nil)]
    }

    public func enchainer(_ sujet: Sujet) async -> Instantane? {
        let l = devant(sujet), cliche = Cliche(lecture: l, refus: flou ? .illisible : nil), delai = vite ? 0 : 0.75
        // Le temps du déclic.
        if !vite { try? await Task.sleep(for: .seconds(0.16)) }
        return Instantane(apercu: Cliche(lecture: l), lecture: Task {
            if delai > 0 { try? await Task.sleep(for: .seconds(delai)) }
            return [cliche]
        })
    }

    public func lire(_ fichiers: [Data], _ sujet: Sujet, origine: Papier.Origine) async -> [Cliche] { echantillon(sujet, origine: origine) ?? [] }

    public func echantillon(_ sujet: Sujet, origine: Papier.Origine) -> [Cliche]? {
        // Un fichier a toutes ses pages.
        var entier = sujet
        entier.cadence = .rafale
        pris = feuillet(entier)
        return [Cliche(lecture: devant(entier), origine: origine)]
    }

    public func image(_ sujet: Sujet, _ lumiere: Lumiere, bas: CGFloat) -> AnyView {
        AnyView(ZStack {
            PapierEnPlace(feuillet: (lumiere.prise ? pris : nil) ?? feuillet(sujet), lumiere: lumiere, bas: bas)
                // Pris, il s'envole vers la pile. Le suivant arrive d'en haut.
                .id(sujet.rang)
                .transition(.asymmetric(insertion: .offset(y: -80).combined(with: .opacity), removal: .identity))
        })
    }

    /// Le papier posé devant l'appareil. Quand il enchaîne, le suivant prend sa place.
    private func devant(_ sujet: Sujet) -> Lecture {
        let l = entier(sujet)
        var feuilles: Int?
        if case .papiers(let ids) = sujet.quoi, let premier = ids.first { feuilles = pile.pages[premier] }
        guard sujet.cadence == .pages || (sujet.cadence == .une && feuilles != nil) else { return l }
        // Le total est sur la dernière.
        let sur = feuilles ?? (l.nature == .releve ? 2 : 3), numero = sujet.rang % sur + 1
        var page = l
        page.folio = Folio(numero: numero, sur: sur, suite: numero < sur, sansTotal: numero < sur)
        return page
    }

    private func entier(_ sujet: Sujet) -> Lecture {
        let rang = sujet.cadence == .rafale ? sujet.rang : 0
        switch sujet.quoi {
        case .papiers(let ids):
            let la = ids.compactMap { pile.papiers[$0] }, factures = la.filter { $0.montant != nil }
            if sujet.cadence == .rafale, !factures.isEmpty { return trompe(factures[rang % factures.count]) }
            return trompe(la.first ?? pile.factureRetrouvee)
        case .geste: return duGeste(sujet, rang)
        case .courrier: return Lecture(nature: .courrier, fournisseur: pile.courrier.expediteur, jour: pile.courrier.jour, montant: pile.courrier.montant)
        case .stock: return Lecture(nature: .ticket, fournisseur: Textes.Bilan.stock, montant: pile.stock)
        }
    }

    private func trompe(_ l: Lecture) -> Lecture {
        guard let erreur, l.nature.duMois, let fin = l.jour else { return l }
        var l = l
        switch erreur {
        case .autreMois:
            l.debut = Jour(annee: fin.annee, mois: max(1, fin.mois - 1), jour: 1)
            l.jour = Jour.fin(duMois: max(1, fin.mois - 1), fin.annee)
        case .unSoir:
            l.debut = nil
            l.jour = Jour(annee: fin.annee, mois: fin.mois, jour: 5)
            (l.montant, l.tva) = (Montant(centimes: 124_850), Montant(centimes: 11_350))
        }
        return l
    }

    /// Chez ce fournisseur, le client sort d'abord le ticket de carte. Chez les autres, une facture par mois.
    private func duGeste(_ sujet: Sujet, _ rang: Int) -> Lecture {
        let n = sujet.essai + rang
        if let chez = pile.ticketCarte.fournisseur, sujet.connus.contains(chez) { return n == 0 ? pile.ticketCarte : pile.factureRetrouvee }
        let montant = Montant(centimes: 21_460 + n * 1_735)
        return Lecture(
            nature: .facture, fournisseur: sujet.connus.first, jour: Jour(annee: 2026, mois: n % 12 + 1, jour: 8), montant: montant,
            tva: Montant(centimes: montant.centimes / 6), numero: String(1_204 + n)
        )
    }

    private func feuillet(_ sujet: Sujet) -> Feuillet {
        switch sujet.quoi {
        case .courrier: Feuillet(pile.courrier)
        case .stock: Feuillet(titre: Textes.Bilan.stock, sous: Textes.Bilan.auTrenteEtUn, pied: [.init(nom: Textes.Envoi.totalCourt, valeur: pile.stock.rond)])
        default: Feuillet(devant(sujet))
        }
    }
}

/// Le papier dessiné, réduit s'il le faut pour laisser la place aux boutons.
struct PapierEnPlace: View {
    let feuillet: Feuillet
    let lumiere: Lumiere
    let bas: CGFloat

    var body: some View {
        GeometryReader { g in
            PapierEclaire(feuillet: feuillet, lumiere: lumiere)
                .scaleEffect(Self.echelle(g.size.height, lumiere, bas: bas), anchor: .top)
                .padding(.top, 27)
                .frame(maxWidth: .infinity)
        }
    }

    static func echelle(_ haut: CGFloat, _ lumiere: Lumiere, bas: CGFloat) -> CGFloat { min(1, max(0.5, (haut - 27 - bas) / PapierEclaire.hauteur(lumiere))) }
}
