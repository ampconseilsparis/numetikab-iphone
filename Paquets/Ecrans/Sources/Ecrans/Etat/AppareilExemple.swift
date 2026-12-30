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

        public init(papiers: [Paiement.ID: Lecture], ticketCarte: Lecture, factureRetrouvee: Lecture, courrier: Courrier, stock: Montant) {
            self.papiers = papiers
            self.ticketCarte = ticketCarte
            self.factureRetrouvee = factureRetrouvee
            self.courrier = courrier
            self.stock = stock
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
    private var pris: [Feuillet] = []

    public init(_ pile: Pile, vite: Bool = false) {
        self.pile = pile
        self.vite = vite
    }

    public func ouvrir() async -> Bool { !coupe }
    public func fermer() {}

    public func voir(_ sujet: Sujet) -> AsyncStream<Int> {
        let n = devant(sujet).count, delai = vite ? 0 : 1.0
        return AsyncStream { sortie in
            let tache = Task {
                sortie.yield(0)
                try? await Task.sleep(for: .seconds(delai))
                if !Task.isCancelled { sortie.yield(n) }
                sortie.finish()
            }
            sortie.onTermination = { _ in tache.cancel() }
        }
    }

    public func prendre(_ sujet: Sujet) async -> [Cliche] {
        pris = feuillets(sujet)
        let lus = devant(sujet)
        // Un ticket de carte ne part pas au cabinet : le temps de le lire se passe ici.
        if !vite, lus.allSatisfy({ $0.nature == .ticketCarte }) { try? await Task.sleep(for: .seconds(1.1)) }
        return lus.map { Cliche(lecture: $0, refus: flou ? .illisible : nil) }
    }

    public func lire(_ fichiers: [Data], _ sujet: Sujet, origine: Papier.Origine) async -> [Cliche] { echantillon(sujet, origine: origine) ?? [] }

    public func echantillon(_ sujet: Sujet, origine: Papier.Origine) -> [Cliche]? {
        pris = feuillets(sujet)
        return devant(sujet).map { Cliche(lecture: $0, origine: origine) }
    }

    public func image(_ sujet: Sujet, _ lumiere: Lumiere, bas: CGFloat) -> AnyView {
        AnyView(PapiersEnPlace(feuillets: lumiere.prise ? pris : feuillets(sujet), lumiere: lumiere, bas: bas))
    }

    /// Les papiers posés devant l'appareil.
    private func devant(_ sujet: Sujet) -> [Lecture] {
        switch sujet.quoi {
        case .papiers(let ids):
            let la = ids.compactMap { pile.papiers[$0] }
            if sujet.plusieurs { return Array(la.filter { $0.montant != nil }.prefix(4)) }
            return [trompe(la.first ?? pile.factureRetrouvee)]
        case .geste: return (0..<(sujet.plusieurs ? 4 : 1)).map { duGeste(sujet, $0) }
        case .courrier: return [Lecture(nature: .courrier, fournisseur: pile.courrier.expediteur, jour: pile.courrier.jour, montant: pile.courrier.montant)]
        case .stock: return [Lecture(nature: .ticket, fournisseur: Textes.Bilan.stock, montant: pile.stock)]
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

    private func feuillets(_ sujet: Sujet) -> [Feuillet] {
        switch sujet.quoi {
        case .courrier: [Feuillet(pile.courrier)]
        case .stock: [Feuillet(titre: Textes.Bilan.stock, sous: Textes.Bilan.auTrenteEtUn, pied: [.init(nom: Textes.Envoi.totalCourt, valeur: pile.stock.rond)])]
        default: devant(sujet).map { Feuillet($0) }
        }
    }
}

/// Les papiers dessinés, réduits s'il le faut pour laisser la place aux boutons.
struct PapiersEnPlace: View {
    let feuillets: [Feuillet]
    let lumiere: Lumiere
    let bas: CGFloat

    var body: some View {
        GeometryReader { g in
            // Quatre papiers se voient en entier au-dessus de leur panneau, même sur un petit iPhone.
            let place = g.size.height - 27 - (lumiere.prise && feuillets.count > 1 ? 288 : bas), haut = PapiersEclaires.hauteur(feuillets.count, lumiere)
            PapiersEclaires(feuillets: feuillets, lumiere: lumiere)
                .scaleEffect(min(1, max(0.5, place / haut)), anchor: .top)
                .padding(.top, 27)
                .frame(maxWidth: .infinity)
        }
    }
}
