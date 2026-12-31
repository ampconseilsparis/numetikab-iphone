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
        /// Les documents que le cabinet peut demander.
        public var demandes: [Fournisseur]
        /// La même société avec des centaines de factures qui manquent, pour photographier une longue liste.
        public var beaucoup: Manque?

        public init(
            papiers: [Paiement.ID: Lecture], ticketCarte: Lecture, factureRetrouvee: Lecture, courrier: Courrier, stock: Montant,
            pages: [Paiement.ID: Int] = [:], demandes: [Fournisseur] = [], beaucoup: Manque? = nil
        ) {
            self.papiers = papiers
            for d in demandes {
                for p in d.paiements { self.papiers[p.id] = Lecture(nature: d.nature, fournisseur: d.nom) }
            }
            self.ticketCarte = ticketCarte
            self.factureRetrouvee = factureRetrouvee
            self.courrier = courrier
            self.stock = stock
            self.pages = pages
            self.demandes = demandes
            self.beaucoup = beaucoup
        }
    }

    let pile: Pile
    /// Tout de suite net : pour photographier un écran.
    private let vite: Bool
    /// Pour montrer ce que dit l'application quand l'appareil photo est coupé, ou qu'une photo ne se lit pas.
    var coupe = false
    var flou = false
    /// Dans la démonstration, c'est le client qui appuie.
    public internal(set) var seul = false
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

    public func voir(_ sujet: Sujet) -> AsyncStream<Vus> {
        // Quand il enchaîne, le papier suivant est déjà dans sa main.
        let delai = vite ? 0 : sujet.papier > 0 || sujet.page > 1 ? 0.6 : 1.0
        // Tout est arrivé : il n'y a plus de papier sur la table. S'il appuie quand même, c'est une facture en plus.
        let fini = sujet.quoi == .papiers([])
        return AsyncStream { sortie in
            let tache = Task {
                sortie.yield(Vus(0))
                try? await Task.sleep(for: .seconds(delai))
                if !Task.isCancelled, !fini { sortie.yield(Vus(1)) }
                sortie.finish()
            }
            sortie.onTermination = { _ in tache.cancel() }
        }
    }

    public func prendre(_ sujet: Sujet) async -> [Cliche] {
        let l = devant(sujet)
        pris = feuillet(sujet)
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
        let lecture = entier(sujet).lecture
        if case .courrier = sujet.quoi { pris = feuillet(sujet) } else { pris = Feuillet(lecture) }
        return [Cliche(lecture: lecture, origine: origine, refus: flou ? .illisible : nil)]
    }

    public func image(_ sujet: Sujet, _ lumiere: Lumiere, cadre: CGRect) -> AnyView {
        AnyView(ZStack {
            // Tant qu'il cherche, la table est vide. Tant que la photo se lit, on ne sait pas encore ce qu'il montrera après.
            if lumiere != .vise, lumiere.prise || !sujet.enLecture {
                PapierEnPlace(feuillet: (lumiere.prise ? pris : nil) ?? feuillet(sujet), lumiere: lumiere, cadre: cadre)
                    // Pris, il s'envole vers sa pochette. Le suivant arrive d'en haut.
                    .id([sujet.papier, sujet.page])
                    .transition(.asymmetric(insertion: .offset(y: -80).combined(with: .opacity), removal: .identity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity))
    }

    /// La page posée devant l'appareil.
    private func devant(_ sujet: Sujet) -> Lecture {
        let (l, paiement) = entier(sujet)
        let feuilles = paiement.flatMap { pile.pages[$0] } ?? (l.nature == .releve ? 2 : 1), sur = max(feuilles, sujet.page)
        guard sur > 1 else { return l }
        var page = l
        // Le total est sur la dernière.
        page.folio = Folio(numero: sujet.page, sur: sur, suite: sujet.page < sur, sansTotal: sujet.page < sur)
        return page
    }

    /// Le papier entier, et le paiement auquel il va.
    private func entier(_ sujet: Sujet) -> (lecture: Lecture, paiement: Paiement.ID?) {
        switch sujet.quoi {
        case .papiers(let ids):
            let la = ids.filter { pile.papiers[$0] != nil }
            guard let touche = la.first, let premier = pile.papiers[touche] else { return (pile.factureRetrouvee, nil) }
            // D'abord celui qu'il a touché. Ensuite, les factures de la liste.
            let autres = la.dropFirst().filter { pile.papiers[$0]?.montant != nil }
            guard sujet.papier > 0, !premier.nature.duMois, !autres.isEmpty else { return (sortir(premier, sujet), touche) }
            let id = autres[(sujet.papier - 1) % autres.count]
            return (sortir(pile.papiers[id] ?? premier, sujet), id)
        case .geste: return (duGeste(sujet), nil)
        case .courrier: return (Lecture(nature: .courrier, fournisseur: pile.courrier.expediteur, jour: pile.courrier.jour, montant: pile.courrier.montant), nil)
        case .stock: return (Lecture(nature: .ticket, fournisseur: Textes.Bilan.stock, montant: pile.stock), nil)
        }
    }

    /// Pour ce paiement-là, le client sort d'abord le ticket de carte. L'application le lui dit, et il retrouve la vraie facture.
    private func sortir(_ l: Lecture, _ sujet: Sujet) -> Lecture {
        guard l.montant != nil, l.jour == pile.ticketCarte.jour, l.montant == pile.ticketCarte.montant else { return trompe(l) }
        return sujet.essai == 0 ? pile.ticketCarte : pile.factureRetrouvee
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

    /// Un fournisseur dont on n'a que le nombre de factures : une par mois.
    private func duGeste(_ sujet: Sujet) -> Lecture {
        let n = sujet.essai + sujet.papier
        let montant = Montant(centimes: 21_460 + n * 1_735)
        return Lecture(
            nature: .facture, fournisseur: sujet.connus.first, jour: Jour(annee: 2026, mois: n % 12 + 1, jour: 8), montant: montant,
            tva: Montant(centimes: montant.centimes / 6), numero: String(1_204 + n)
        )
    }

    private func feuillet(_ sujet: Sujet) -> Feuillet {
        switch sujet.quoi {
        case .courrier: Feuillet(pile.courrier)
        case .stock: Feuillet(titre: Textes.Bilan.stock, sous: Textes.Bilan.au(Jour(annee: 2026, mois: 12, jour: 31)), pied: [.init(nom: Textes.Envoi.totalCourt, valeur: pile.stock.rond)])
        default: Feuillet(devant(sujet))
        }
    }
}

/// Le papier dessiné, posé sur la table à la place du cadre vide.
struct PapierEnPlace: View {
    let feuillet: Feuillet
    let lumiere: Lumiere
    let cadre: CGRect

    var body: some View {
        FeuilletVue(feuillet: feuillet, lu: lumiere == .lu, zoom: FeuilletVue.zoom(cadre.size))
            .overlay { Color.white.opacity(lumiere == .eclair ? 0.9 : 0).accessibilityHidden(true) }
            .blur(radius: lumiere == .refus ? 2.2 : 0)
            .overlay {
                if lumiere != .lu {
                    Coins(long: 38, rayon: 14)
                        .stroke(lumiere == .refus ? Color.jaune : .mentheVive, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .padding(-15.5)
                }
            }
            .position(x: cadre.midX, y: cadre.midY)
    }
}
