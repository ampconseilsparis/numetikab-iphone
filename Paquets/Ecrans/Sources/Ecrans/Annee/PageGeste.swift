import Noyau
import SwiftUI

/// Un geste, et toute l'année de ce fournisseur est réglée. Le stock et la caisse, ou un fournisseur dont le cabinet ne donne que le nombre de factures : les autres ont `PageFournisseur`.
struct PageGeste: View {
    let espace: Espace
    let id: Geste.ID

    var body: some View {
        if let g = espace.geste(id) {
            let force = espace.force == id
            Feuille(remonte: force) {
                EnTetePage(titre: g.genre == .chiffres ? Textes.Bilan.au(espace.bilan?.dernierJour) : g.nom) { espace.revenir() }
                // Avant les mois : sur un petit iPhone, sa dernière ligne passait sous les boutons.
                if force { Avertissement(alertes: alertes(g)).transition(.offset(y: 12).combined(with: .opacity)) }
                if g.genre != .chiffres { CarteMois(g, lettres: espace.bilan?.lettres ?? Textes.Bilan.lettres) }
                SuiteDuGeste(espace: espace, geste: g)
            }
            .bas { BoutonsGeste(espace: espace, geste: g, force: force) }
        }
    }

    private func alertes(_ g: Geste) -> [Alerte] {
        guard g.genre == .chiffres else { return PasserOutre.sansFacture(g.montantManquant, piece: g.piece, collaborateur: espace.collaborateur) }
        return PasserOutre.chiffres(stock: espace.repris.contains(.stock), caisse: espace.repris.contains(.caisse), collaborateur: espace.collaborateur)
    }
}

/// Où il en est : le mail à envoyer, les étapes d'un fichier, ou ce qui va se passer.
struct SuiteDuGeste: View {
    let espace: Espace
    let geste: Geste
    /// Ses factures sont dessous, une par une : le mail se replie, et ce qui est arrivé n'a plus de carte.
    var court = false

    var body: some View {
        let g = geste
        switch g.etat {
        case nil:
            switch g.genre {
            case .mail: MailPret(espace: espace, courriel: espace.courriel(g), replie: court)
            case .fichier: if let etapes = g.etapes, !etapes.isEmpty { Etapes(etapes: etapes) }
            case .chiffres: DeuxChiffres(espace: espace)
            }
        case .demande:
            CarteMot(titre: Textes.Bilan.parti, texte: g.demandeLe.map { Textes.Bilan.attente($0, aujourdhui: espace.aujourdhui, seul: espace.arriveSeul) } ?? Textes.Bilan.reponse(seul: espace.arriveSeul))
        case .lecture:
            CarteMot(titre: (g.recus ?? 0) > 0 ? Textes.Bilan.etat(g, aujourdhui: espace.aujourdhui) : Textes.Bilan.arrive, texte: Textes.Bilan.onRange)
        case .attend:
            let n = max(1, g.enRoute ?? 1)
            CarteMot(titre: Textes.Factures.attendReseau(n), texte: n > 1 ? Textes.Factures.partiraSeul : Textes.Factures.partiraSeulUn)
        case .force where g.genre == .chiffres:
            CarteMot(titre: Textes.Bilan.repris, texte: espace.repris == [.caisse] ? Textes.Alertes.caisse(espace.collaborateur) : Textes.Alertes.stock(espace.collaborateur))
        case .force:
            CarteMot(titre: Textes.Bilan.sans(g.piece), texte: Textes.Bilan.sansSuite(g.piece))
        case .recu:
            if !court { CarteMot(titre: Textes.Bilan.etat(g, aujourdhui: espace.aujourdhui), texte: g.ensuite ?? Textes.Bilan.rangee) }
        }
    }
}

// MARK: Les boutons

struct BoutonsGeste: View {
    let espace: Espace
    let geste: Geste
    let force: Bool
    /// Le fournisseur dont la page montre les factures une par une : l'appareil photo les prend alors l'une après l'autre.
    var chez: String?

    var body: some View {
        VStack(spacing: force ? 9 : 2) {
            switch geste.etat {
            case nil:
                switch geste.genre {
                case .mail: aFaire(Textes.Bilan.envoyerMail, chez == nil ? Textes.Bilan.jaDeja(geste.piece) : Textes.Accueil.photo, principal: ecrire, second: photographier)
                case .fichier where geste.unParUn: aFaire(Textes.Factures.photos(combien), Textes.Accueil.fichier, principal: photographier, second: fichiers)
                // Sans mail tout prêt, il envoie celles qu'il a, en photo.
                case .fichier:
                    let mail = geste.corps != nil
                    aFaire(Textes.Bilan.choisir, mail ? Textes.Bilan.ecrire : Textes.Factures.photo, principal: choisir, second: { if mail { ecrire() } else { photographier() } })
                case .chiffres: chiffres
                }
            case .demande:
                if force {
                    Button(Textes.Bilan.reecrire, action: ecrire).buttonStyle(BoutonPrincipal())
                    Button(Textes.Bilan.jeSaisRien, action: outre).buttonStyle(BoutonSecond(large: true))
                } else {
                    Button(Textes.Bilan.jaRecu(geste.piece), action: reprendre).buttonStyle(BoutonPrincipal())
                    Button(Textes.Bilan.plusRien, action: outre).buttonStyle(BoutonLien())
                    Button(Textes.Bilan.pasEnvoye) { espace.seRaviser(geste) }.buttonStyle(BoutonLien())
                }
            case .lecture:
                Button(Textes.Bilan.autreFichier, action: choisir).buttonStyle(BoutonSecond(large: true))
            case .force:
                Button(geste.genre == .chiffres ? Textes.Bilan.donner : Textes.Bilan.jaRetrouve(geste.piece), action: reprendre).buttonStyle(BoutonPrincipal())
                if geste.genre != .chiffres { Button(Textes.Bilan.changerDAvis) { espace.seRaviser(geste) }.buttonStyle(BoutonLien()) }
            case .recu, .attend: EmptyView()
            }
        }
    }

    @ViewBuilder private func aFaire(_ nom: String, _ autre: String, principal: @escaping () -> Void, second: @escaping () -> Void) -> some View {
        if force {
            Button(nom, action: principal).buttonStyle(BoutonPrincipal())
            Button(Textes.Bilan.jeSais, action: outre).buttonStyle(BoutonSecond(large: true))
        } else {
            CoteACote {
                Button(autre, action: second).buttonStyle(BoutonSecond())
                Button(nom, action: principal).buttonStyle(BoutonPrincipal())
            }
            Button(Textes.Bilan.continuerSans, action: outre).buttonStyle(BoutonLien())
        }
    }

    @ViewBuilder private var chiffres: some View {
        if force {
            Button(Textes.Bilan.donner) { espace.redonnerChiffres() }.buttonStyle(BoutonPrincipal())
            Button(Textes.Bilan.garderAnDernier, action: outre).buttonStyle(BoutonSecond(large: true))
        } else {
            Button(Textes.Bilan.valider) { Task { await espace.donnerChiffres(geste) } }.buttonStyle(BoutonPrincipal())
            // Les deux chiffres sont là : il sait.
            let sait = espace.stock != nil && espace.caisse != nil
            Button(Textes.Bilan.jeNeSaisPas) { espace.reprendreAnDernier(geste) }.buttonStyle(BoutonLien()).disabled(sait).opacity(sait ? 0.35 : 1)
        }
    }

    private func ecrire() { Task { await espace.ecrire(geste) } }
    private func outre() { Task { await espace.passerOutre(geste) } }
    private func choisir() { espace.choisir(.fichiers, pour: .geste(geste.id)) }
    /// Un ou plusieurs fichiers : chacun trouve sa ligne.
    private func fichiers() { if let chez { espace.choisir(.fichiers, pour: .papier(nil), chez: chez) } else { choisir() } }
    /// Celles de ce mois avec les plus anciennes.
    private var combien: Int { chez.flatMap { espace.chez($0)?.manquent } ?? geste.aTrouver }

    /// Un relevé, un échéancier : un seul papier répond pour toute l'année. Des factures, il les faut toutes, et chacune trouve sa ligne.
    private func photographier() {
        if let chez, geste.piece != .releve, geste.piece != .echeancier { espace.photographier(.papier(nil), chez: chez) } else { espace.photographier(.geste(geste.id)) }
    }

    /// Le papier est là, finalement : le fichier d'un fournisseur, ou une photo.
    private func reprendre() {
        switch geste.genre {
        case .fichier where geste.unParUn: photographier()
        case .fichier: choisir()
        case .mail: photographier()
        case .chiffres: espace.redonnerChiffres(geste)
        }
    }
}

// MARK: Les mois

/// Combien il en manque, et quand : un rond par facture au-dessus de son mois. Au-delà de trois, un nombre.
struct CarteMois: View {
    struct Colonne: Hashable, Identifiable {
        let id: Int
        let lettre: String
        let nombre: Int
    }

    let titre: String
    let montant: String
    /// Vide quand tout est du même mois : il n'y a rien à montrer.
    let colonnes: [Colonne]
    /// Tout est là.
    var recu = false
    /// Ce qu'en dit VoiceOver.
    var dit: String?

    var body: some View {
        let haut = colonnes.map(\.nombre).max() ?? 0
        Carte {
            VStack(spacing: 11) {
                DeuxBouts {
                    Text(titre).texte(16.5, .semibold, .encre)
                } droite: {
                    if !montant.isEmpty { Text(montant).texte(16.5, .semibold, .encre).monospacedDigit() }
                }
                if !colonnes.isEmpty {
                    HStack(spacing: 0) {
                        ForEach(colonnes) { c in
                            VStack(spacing: 4) {
                                ZStack(alignment: .bottom) {
                                    Color.clear.frame(height: haut > 3 ? 18 : CGFloat(max(1, haut)) * 13 - 4)
                                    nombre(c.nombre, enChiffres: haut > 3)
                                }
                                Text(c.lettre).font(.system(size: 12)).foregroundStyle(Color.gris)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((dit ?? titre) + (montant.isEmpty ? "" : ", " + montant))
    }

    @ViewBuilder private func nombre(_ n: Int, enChiffres: Bool) -> some View {
        if n == 0 || recu {
            Circle().fill(recu ? Color.vert : Color(0xC9F0EA)).frame(width: 5, height: 5).frame(height: enChiffres ? 18 : 9)
        } else if enChiffres {
            Text(String(n)).font(.system(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(Color.encreDouce).lineLimit(1).minimumScaleFactor(0.6).frame(height: 18)
        } else {
            VStack(spacing: 4) {
                ForEach(0..<n, id: \.self) { _ in Circle().strokeBorder(Color(0x7F91BC), lineWidth: 2).frame(width: 9, height: 9) }
            }
        }
    }
}

extension CarteMois {
    /// Un geste dont le cabinet ne donne que les nombres. `lettres` : celles de l'exercice, dans l'ordre.
    init(_ g: Geste, lettres: [String]) {
        // Ce qui manque encore. Une fois tout reçu, ce que ça pesait.
        self.init(titre: Textes.Bilan.combien(g), montant: (g.etat == .recu ? g.montant : g.montantManquant).rond,
                  colonnes: g.parMois.enumerated().map { Colonne(id: $0.offset, lettre: lettres[$0.offset % 12], nombre: $0.element) },
                  recu: g.etat == .recu, dit: Textes.Bilan.parMois(g))
    }
}

struct CarteMot: View {
    let titre: String
    let texte: String

    var body: some View {
        Carte {
            VStack(alignment: .leading, spacing: 4) {
                Text(titre).texte(16.5, .semibold, .encre)
                Text(Typo.afficher(texte)).texte(15, .regular, .encreDouce).lineSpacing(3)
            }
            .padding(16)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Le mail

private struct MailPret: View {
    let espace: Espace
    let courriel: Courriel
    /// Il se lit d'une touche.
    let replie: Bool
    @State private var ouvert = false

    private var adresse: String { espace.societe?.adressePapiers ?? "" }

    var body: some View {
        let entier = ouvert || !replie
        Carte {
            VStack(alignment: .leading, spacing: 0) {
                entete(Textes.Bilan.a, courriel.a)
                Trait()
                entete(Textes.Bilan.objet, courriel.objet)
                Trait()
                if entier {
                    Text(corps).texte(15.5, .regular, .encreDouce).lineSpacing(3)
                        .padding(.top, 13)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                } else {
                    Button(Textes.Pochettes.lireLeMail) { withAnimation(espace.mouvement(.glisse)) { ouvert = true } }
                        .buttonStyle(BoutonLien())
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, entier ? 16 : 2)
        }
        Text(Textes.Bilan.reponse(seul: !adresse.isEmpty)).texte(14.5, .regular, .gris).padding(.leading, 4)
    }

    private func entete(_ nom: String, _ valeur: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(nom).texte(15, .regular, .gris).frame(minWidth: 46, alignment: .leading)
            Text(Typo.afficher(valeur)).texte(15, .semibold, .encre)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 41)
        .accessibilityElement(children: .combine)
    }

    /// L'adresse de réponse est surlignée : c'est elle qui fait tout arriver tout seul.
    private var corps: AttributedString {
        var t = AttributedString(Typo.afficher(courriel.corps))
        if !adresse.isEmpty, let ou = t.range(of: Typo.afficher(adresse)) {
            t[ou].backgroundColor = .surligne
            t[ou].foregroundColor = .encre
            t[ou].inlinePresentationIntent = .stronglyEmphasized
        }
        return t
    }
}

// MARK: Le fichier

private struct Etapes: View {
    let etapes: [String]

    var body: some View {
        Carte {
            VStack(alignment: .leading, spacing: 13) {
                ForEach(Array(etapes.enumerated()), id: \.offset) { i, e in
                    HStack(alignment: .firstTextBaseline, spacing: 13) {
                        Text(String(i + 1)).texte(14, .semibold, .lien)
                            .frame(minWidth: 28, minHeight: 28)
                            .background(Color.bleuPale, in: .circle)
                        Text(Typo.afficher(e)).texte(15.5, .regular, .encre).lineSpacing(2)
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(16)
        }
    }
}

// MARK: Le stock et la caisse

private struct DeuxChiffres: View {
    @Bindable var espace: Espace
    @FocusState private var champ: ChampChiffre?

    var body: some View {
        Group {
            CarteChiffre(qui: .stock, nom: Textes.Bilan.stock, sous: Textes.Bilan.stockSous, avant: espace.bilan?.stockPrecedent, repris: espace.repris.contains(.stock), valeur: $espace.stock, champ: $champ, photo: { espace.photographier(.stock) }) {
                espace.ecrit(.stock)
            }
            CarteChiffre(qui: .caisse, nom: Textes.Bilan.caisse, sous: Textes.Bilan.caisseSous, avant: espace.bilan?.caissePrecedente, repris: espace.repris.contains(.caisse), valeur: $espace.caisse, champ: $champ) {
                espace.ecrit(.caisse)
            }
        }
        .onChange(of: champ) { if let champ { espace.champ = champ } }
        .onChange(of: espace.champ) { champ = espace.champ }
    }
}

private struct CarteChiffre: View {
    let qui: ChampChiffre
    let nom: String
    let sous: String
    let avant: Montant?
    /// Repris de l'an dernier, et pas encore corrigé.
    let repris: Bool
    @Binding var valeur: Montant?
    let champ: FocusState<ChampChiffre?>.Binding
    /// Ce chiffre se lit aussi sur une photo.
    var photo: (() -> Void)?
    /// Il écrit lui-même ce chiffre.
    let ecrit: () -> Void
    @State private var texte = ""

    var body: some View {
        Carte {
            VStack(alignment: .leading, spacing: 0) {
                Text(nom).texte(16.5, .semibold, .encre)
                Text(sous).texte(14.5, .regular, .encreDouce).padding(.top, 2)
                HStack(spacing: 8) {
                    TextField(nom, text: $texte, prompt: Text(verbatim: ""))
                        .texte(24, .bold, .encre)
                        .keyboardType(.decimalPad)
                        .focused(champ, equals: qui)
                        .accessibilityLabel(Textes.Bilan.enEuros(nom))
                    Text(Textes.euros).texte(20, .semibold, .gris).accessibilityHidden(true)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 58)
                .background(Color.fond, in: .rect(cornerRadius: 14))
                .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(champ.wrappedValue == qui ? Color.violetFonce : .bordure, lineWidth: 1.5) }
                .contentShape(.rect)
                .onTapGesture { champ.wrappedValue = qui }
                .padding(.top, 11)
                if avant != nil || repris || photo != nil {
                    DeuxBouts {
                        // Même quand on ne connaît pas celui de l'an dernier : le cabinet, lui, le retrouvera.
                        if repris { Text(Textes.Bilan.repris).texte(14, .regular, .gris) } else if let avant { Text(Textes.Bilan.anDernier(avant)).texte(14, .regular, .gris) }
                    } droite: {
                        if let photo {
                            Button(action: photo) { Label(Textes.Bilan.photoStock, systemImage: Icone.photo.rawValue) }.buttonStyle(BoutonLien())
                        }
                    }
                    .padding(.top, photo == nil ? 8 : 0)
                }
            }
            .padding(16)
        }
        .onAppear { if let valeur { texte = Self.ecrire(valeur) } }
        .onChange(of: valeur) { if Montant(lu: texte) != valeur { texte = valeur.map(Self.ecrire) ?? "" } }
        .onChange(of: texte) {
            let propre = Self.ranger(texte)
            if propre != texte { texte = propre }
            let lu = Montant(lu: propre)
            guard lu != valeur else { return }
            valeur = lu
            ecrit()
        }
    }

    private static func ecrire(_ m: Montant) -> String {
        m.centimes.isMultiple(of: 100) ? Montant.milliers(m.centimes / 100) : String(m.complet.dropLast(2))
    }

    /// « 2340 » devient « 2 340 » pendant qu'on l'écrit, et les centimes s'arrêtent à deux.
    private static func ranger(_ t: String) -> String {
        let bouts = t.split(maxSplits: 1, omittingEmptySubsequences: false) { $0 == "," || $0 == "." }
        let entier = (bouts.first ?? "").filter { ("0"..."9").contains($0) }.prefix(8)
        guard let n = Int(entier) else { return "" }
        let centimes = bouts.count > 1 ? "," + bouts[1].filter { ("0"..."9").contains($0) }.prefix(2) : ""
        return Montant.milliers(n) + centimes
    }
}
