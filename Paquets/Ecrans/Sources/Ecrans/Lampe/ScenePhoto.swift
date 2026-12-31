import Noyau
import SwiftUI

/// Prendre un papier en photo, puis voir ce que le robot en a compris.
struct ScenePhoto: View {
    let espace: Espace

    var body: some View {
        let prise = espace.prise, empilee = !prise.pile.isEmpty
        ZStack(alignment: .bottom) {
            // Une fois l'appareil refermé, les photos de la pile prennent la place de l'image.
            if prise.etape != .coupe, prise.ouverte || !empilee {
                espace.appareil.image(espace.sujet, lumiere, bas: lumiere.prise ? 0 : bas)
                    .accessibilityLabel(lumiere.prise ? "" : Textes.Voix.viseur)
            }
            if empilee, prise.etape != .coupe { PilePhotos(espace: espace, bas: bas) }
            Group {
                switch prise.etape {
                case .vise, .net, .prend: commandes
                // Les photos s'ouvrent sous la lampe : il n'y a rien à toucher.
                case .lit: if !empilee { commandes }
                case .enMain: PanneauEnMain(espace: espace)
                case .lus(let ids): PanneauLus(espace: espace, papiers: ids.compactMap(espace.papier))
                case .carte(let l, let force): PanneauTicketCarte(espace: espace, lecture: l, force: force)
                case .doute(let l, let choix): PanneauDoute(espace: espace, lecture: l, choix: choix)
                case .inconnu(let l): PanneauInconnu(espace: espace, lecture: l)
                case .autreMois(let l, let p): PanneauPasLeBon(espace: espace, lecture: l, paiement: p)
                case .partiel(let l, let p): PanneauPasLeBon(espace: espace, lecture: l, paiement: p, partiel: true)
                case .bonne(let l): PanneauBonne(espace: espace, lecture: l)
                case .garde(let n): PanneauGarde(espace: espace, combien: n)
                case .deja: PanneauDeja(espace: espace)
                case .refus(let r): PanneauRefus(espace: espace, refus: r)
                case .coupe: PanneauCoupe(espace: espace)
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private var lumiere: Lumiere {
        switch espace.prise.etape {
        case .vise, .net, .lit: espace.prise.vus > 0 ? .net : .vise
        case .prend: .eclair
        case .refus: .refus
        default: .lu
        }
    }

    // MARK: Le déclencheur

    /// Ce que cachent les boutons.
    private var bas: CGFloat { espace.aChoisir ? 172 : 126 }

    private var commandes: some View {
        VStack(spacing: 4) {
            if espace.aChoisir { BandeSuite(espace: espace).transition(.opacity) }
            ZStack {
                if !espace.prise.pile.isEmpty { lesTas }
                declencheur
                if !espace.prise.pile.isEmpty { laFin }
            }
            .padding(.horizontal, 20)
        }
        .padding(.bottom, 24)
        .dynamicTypeSize(...(.xxLarge))
    }

    private var declencheur: some View {
        Button { Task { await espace.declencher() } } label: {
            Text(Textes.Envoi.prendre).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(Color.encre)
                .frame(width: 66, height: 66)
                .background(.white, in: .circle)
                .padding(4.5)
                .overlay {
                    Circle().stroke(espace.prise.etape == .vise ? Color.jaune : .menthe.opacity(espace.prise.compte ? 0.28 : 1), lineWidth: 4.5)
                    if espace.prise.compte { Anneau() }
                }
                .padding(4.5)
                .contentShape(.circle)
        }
        .buttonStyle(BoutonRond())
        .disabled([.lit, .prend].contains(espace.prise.etape))
        .opacity(espace.prise.etape == .lit ? 0.45 : 1)
        .accessibilityLabel(Textes.Envoi.prendreLong)
    }

    /// Un petit tas par papier : ils sont dessinés derrière, avec les photos. Ici, seulement le doigt.
    private var lesTas: some View {
        Button { espace.tenirPile() } label: {
            Color.clear.frame(width: 126, height: 80).contentShape(.rect)
        }
        .buttonStyle(BoutonRond())
        .accessibilityLabel(Textes.Envoi.prises(espace.prise.papiers, photos: espace.prise.pile.count))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var laFin: some View {
        let n = espace.prise.papiers
        return Button { Task { await espace.terminer() } } label: {
            VStack(spacing: 0) {
                Text(Textes.envoyer)
                if n > 1 {
                    Text(Textes.Envoi.combien(n, espace.natureVisee)).texte(12.5, .medium, .encreDouce).monospacedDigit().contentTransition(.numericText())
                }
            }
        }
        .buttonStyle(BoutonFin())
        .accessibilityLabel(Textes.Envoi.envoyerLong(n, espace.natureVisee))
        .disabled(espace.prise.etape == .prend)
        .frame(maxWidth: 118, alignment: .trailing)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .transition(.opacity)
    }
}

/// Il se remplit tant que le papier ne bouge pas. Plein, la photo part.
private struct Anneau: View {
    @Environment(\.pose) private var pose
    @State private var plein = false

    var body: some View {
        Circle().trim(from: 0, to: pose ? 0.62 : plein ? 1 : 0)
            .stroke(Color.menthe, style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .onAppear { withAnimation(.linear(duration: DeclicSeul.compte)) { plein = true } }
            .accessibilityHidden(true)
    }
}

private struct BoutonRond: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.enfonce(configuration.isPressed) }
}

private struct BoutonFin: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .texte(15, .semibold, .encre)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background(.white, in: .capsule)
            .enfonce(configuration.isPressed)
    }
}

/// Ce que sera la prochaine photo : « Page 2 », ou « Autre facture ». Le robot a déjà choisi, et un doigt suffit pour changer.
private struct BandeSuite: View {
    let espace: Espace
    @Namespace private var ici

    var body: some View {
        HStack(spacing: 0) {
            choix(Textes.Envoi.page(espace.pageSuivante), suite: true)
            choix(Textes.Envoi.autreFacture, suite: false)
        }
        .padding(.horizontal, 6)
        .sensoryFeedback(.selection, trigger: espace.laSuite)
    }

    private func choix(_ nom: String, suite: Bool) -> some View {
        let choisi = espace.laSuite == suite
        return Button { espace.annoncer(suite: suite) } label: {
            Text(nom).texte(15, .semibold, choisi ? .jaune : .ciel)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 16)
                .frame(minHeight: 36)
                .background { if choisi { Capsule().fill(.white.opacity(0.14)).matchedGeometryEffect(id: 0, in: ici) } }
                .padding(.vertical, 4)
                .contentShape(.rect)
        }
        .buttonStyle(BoutonRond())
        .accessibilityAddTraits(choisi ? .isSelected : [])
    }
}

// MARK: Pas encore envoyées

/// Il a touché le tas, ou la croix. Rien ne part et rien ne s'efface sans qu'il le dise.
private struct PanneauEnMain: View {
    let espace: Espace

    var body: some View {
        let photos = espace.prise.pile.count, papiers = espace.prise.papiers
        let noms = Textes.Envoi.noms(espace.documentVise(espace.prise.but).map { [$0.0.nom] } ?? espace.prise.pile.flatMap(\.cliches).compactMap(\.lecture.fournisseur))
        PanneauBas {
            VStack(alignment: .leading, spacing: 4) {
                TitrePanneau(Textes.Envoi.prises(papiers, photos: photos))
                if !noms.isEmpty { Text(Typo.afficher(noms)).texte(15, .regular, .encreDouce) }
            }
        } boutons: {
            CoteACote {
                Button(Textes.Envoi.encore) { espace.continuerPile() }.buttonStyle(BoutonSecond())
                Button(Textes.envoyer) { Task { await espace.terminer() } }.buttonStyle(BoutonPrincipal())
            }
            HStack(spacing: 26) {
                if photos > 1 { Button(Textes.Envoi.effacerDerniere) { espace.effacerDerniere() }.buttonStyle(BoutonLien()) }
                Button(Textes.Envoi.effacer(photos)) { espace.effacerPile() }.buttonStyle(BoutonLien())
            }
        }
    }
}

// MARK: C'est lu

private struct PanneauLus: View {
    let espace: Espace
    let papiers: [Papier]

    var body: some View {
        PanneauBas {
            if let p = papiers.first {
                if papiers.count == 1 {
                    TitreLu(nom: p.fournisseur, montant: p.montant?.complet, sous: sous(p))
                } else {
                    // Les ventes de la caisse ne s'ajoutent pas aux achats.
                    let achats = papiers.filter { $0.sens == .achat }, comptes = achats.isEmpty ? papiers : achats
                    TitreLu(nom: Textes.Envoi.papiers(papiers.count), montant: total(\.montant, comptes)?.complet, sous: total(\.tva, achats).map(Textes.Envoi.baisse) ?? "")
                }
                Trajet(papiers, aujourdhui: espace.aujourdhui).padding(.top, 12)
            }
            ResteDuLot(espace: espace)
        } boutons: {
            Suite(espace: espace, fin: Textes.Envoi.derniere)
        }
    }

    private func total(_ quoi: KeyPath<Papier, Montant?>, _ lesquels: [Papier]) -> Montant? {
        let sommes = lesquels.compactMap { $0[keyPath: quoi] }
        return sommes.isEmpty ? nil : sommes.reduce(.zero, +)
    }

    private func sous(_ p: Papier) -> String {
        if p.nature.duMois { return Textes.Envoi.periode(p.nature, p.debut, p.jour) }
        return p.sens == .achat ? p.tva.map(Textes.Envoi.baisse) ?? Textes.Envoi.description(p) : Textes.Envoi.description(p)
    }
}

/// Une facture de l'année. S'il en faut plusieurs, on dit où on en est.
private struct PanneauBonne: View {
    let espace: Espace
    let lecture: Lecture

    var body: some View {
        let g = espace.gesteVise.flatMap { $0.suffitDUn ? nil : $0 }, encore = g == nil ? 0 : espace.aPrendreEncore
        let complete = g == nil && lecture.absentes.isEmpty
        PanneauBas {
            VStack(alignment: .leading, spacing: 4) {
                TitrePanneau(g.map { Textes.Bilan.recues($0.recus ?? $0.nombre, sur: $0.nombre) } ?? (complete ? Textes.TicketCarte.complet : Textes.TicketCarte.recu))
                Text(encore > 0 ? Textes.Bilan.encore(encore) : Textes.TicketCarte.suite).texte(15, .regular, .encreDouce)
            }
            if complete { Mentions(lecture: lecture).padding(.top, 12) }
            ResteDuLot(espace: espace)
        } boutons: {
            Suite(espace: espace, fin: Textes.continuer)
        }
    }
}

/// Le réseau manque, ou le cabinet ne répond pas : le papier est en sûreté ici, et il partira tout seul.
private struct PanneauGarde: View {
    let espace: Espace
    let combien: Int

    var body: some View {
        PanneauBas {
            HStack(spacing: 13) {
                Pastille(icone: Icone.nuage.rawValue, cote: 44, fond: .ambreClair, encre: .ambreFonce)
                VStack(alignment: .leading, spacing: 3) {
                    TitrePanneau(Textes.Factures.attendReseau(combien))
                    Text(combien > 1 ? Textes.Factures.partiraSeul : Textes.Factures.partiraSeulUn).texte(15, .regular, .encreDouce)
                }
            }
            ResteDuLot(espace: espace, attente: false)
        } boutons: {
            Suite(espace: espace)
        }
    }
}

private struct PanneauDeja: View {
    let espace: Espace

    var body: some View {
        PanneauBas {
            VStack(alignment: .leading, spacing: 4) {
                TitrePanneau(Textes.Envoi.deja)
                Text(Textes.Envoi.dejaSous).texte(15, .regular, .encreDouce)
            }
            ResteDuLot(espace: espace)
        } boutons: {
            Suite(espace: espace)
        }
    }
}

/// Dans un lot, ceux qui sont à reprendre, et ceux qui attendent encore.
private struct ResteDuLot: View {
    let espace: Espace
    var attente = true

    var body: some View {
        let refaire = espace.prise.refaire, attendent = attente ? espace.attendent : 0
        if refaire > 0 { ligne(Textes.Envoi.aRefaire(refaire), .ambreFonce) }
        if attendent > 0 { ligne(Textes.Factures.attendReseau(attendent), .encreDouce) }
    }

    private func ligne(_ texte: String, _ couleur: Color) -> some View {
        Text(texte).texte(15, .medium, couleur).lineSpacing(2).padding(.top, 12)
    }
}

/// « Terminer », avec « Photo suivante » tant qu'il en reste.
private struct Suite: View {
    let espace: Espace
    var fin = Textes.Envoi.terminer

    var body: some View {
        if espace.aPrendreEncore > 0 {
            CoteACote {
                Button(Textes.Envoi.terminer) { espace.terminerGeste() }.buttonStyle(BoutonSecond())
                Button(espace.prise.origine == .fichier ? Textes.Envoi.fichierSuivant : Textes.Envoi.suivante) { espace.suivante() }.buttonStyle(BoutonPrincipal())
            }
        } else {
            Button(fin) { espace.terminerGeste() }.buttonStyle(BoutonPrincipal())
        }
    }
}

// MARK: C'est le ticket de carte

private struct PanneauTicketCarte: View {
    let espace: Espace
    let lecture: Lecture
    let force: Bool

    var body: some View {
        PanneauBas(choix: AnyHashable(force)) {
            VStack(alignment: .leading, spacing: 4) {
                TitrePanneau(force ? Textes.TicketCarte.queCa : Textes.TicketCarte.manque(lecture.absentes.count))
                Text(Textes.TicketCarte.pourquoi).texte(15, .regular, .encreDouce)
            }
            .padding(.bottom, 12)
            if force {
                Avertissement(alertes: PasserOutre.sansFacture(lecture.montant, collaborateur: espace.collaborateur))
            } else {
                Mentions(lecture: lecture)
            }
            ResteDuLot(espace: espace, attente: false)
        } boutons: {
            if force {
                VStack(spacing: 9) {
                    Button(Textes.TicketCarte.double) { Task { await espace.demanderDouble() } }.buttonStyle(BoutonPrincipal())
                    Button(Textes.TicketCarte.jeSais, action: accepter).buttonStyle(BoutonSecond(large: true))
                }
            } else {
                CoteACote {
                    Button(Textes.TicketCarte.double) { Task { await espace.demanderDouble() } }.buttonStyle(BoutonSecond())
                    Button(Textes.TicketCarte.reprendre) { espace.reprendrePhoto() }.buttonStyle(BoutonPrincipal())
                }
                Button(Textes.TicketCarte.jeNaiQueCa) { espace.avertir(lecture) }.buttonStyle(BoutonLien())
            }
        }
    }

    private func accepter() { Task { await espace.accepterTicket(lecture) } }
}

/// Les quatre choses sans lesquelles un papier ne vaut pas facture.
private struct Mentions: View {
    let lecture: Lecture

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible())], spacing: 9) {
            ForEach(Lecture.Mention.allCases) { m in
                let la = lecture.contient(m)
                HStack(spacing: 10) {
                    Image(systemName: (la ? Icone.coche : .croix).rawValue).font(.system(size: 14, weight: .bold))
                    Text(Textes.TicketCarte.mention(m)).texte(15, .semibold)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(la ? Color.vertFonce : Color(0x7A4B00))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(la ? Color(0xE8F8F5) : .ambreClair, in: .rect(cornerRadius: 13))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Textes.TicketCarte.presence(m, la: la))
            }
        }
    }
}

// MARK: Un doute

private struct PanneauDoute: View {
    let espace: Espace
    let lecture: Lecture
    let choix: [Paiement.ID]

    var body: some View {
        // La ligne qu'il a touchée en dit plus que ce qui se lit mal sur le papier.
        let nature = choix.first.flatMap { espace.fournisseur(de: $0)?.0.nature } ?? lecture.nature
        PanneauBas {
            TitrePanneau(Textes.Envoi.laquelle(choix.count, nature)).padding(.bottom, 6)
            ForEach(choix, id: \.self) { id in
                if let (f, p) = espace.fournisseur(de: id) {
                    if id != choix.first { Trait() }
                    Button { Task { await espace.trancher(id) } } label: {
                        HStack(spacing: 12) {
                            DeuxBouts {
                                NomEtSous(nom: f.nom, sous: Textes.Envoi.choix(f, p))
                            } droite: {
                                if let m = p.montant { Text(m.complet).texte(16, .semibold, .encre).monospacedDigit() }
                            }
                            Chevron()
                        }
                        .padding(.vertical, 9)
                        .frame(minHeight: 60)
                    }
                    .buttonStyle(BoutonLigne())
                }
            }
        } boutons: {
            Button(Textes.Envoi.aucune(choix.count, lecture.nature)) { Task { await espace.trancher(nil) } }.buttonStyle(BoutonSecond(large: true))
        }
    }
}

/// Le relevé d'un autre mois, ou un morceau seulement : il peut quand même partir.
private struct PanneauPasLeBon: View {
    let espace: Espace
    let lecture: Lecture
    let paiement: Paiement.ID
    var partiel = false

    var body: some View {
        let voulu = espace.fournisseur(de: paiement)
        PanneauBas {
            TitreLu(nom: voulu?.0.nom ?? Textes.Factures.nom(lecture.nature), montant: lecture.montant?.complet,
                    sous: lecture.jour.map { Textes.Envoi.periode(lecture.nature, lecture.debut, $0) } ?? Textes.Factures.nom(lecture.nature))
        } boutons: {
            VStack(spacing: 9) {
                Group {
                    if espace.prise.origine == .fichier {
                        Button(Textes.Envoi.autreFichier) { espace.autreFichier() }
                    } else {
                        Button(Textes.Envoi.reprendre) { espace.reprendrePhoto() }
                    }
                }
                .buttonStyle(BoutonPrincipal())
                Button(partiel ? Textes.Envoi.enMorceaux(lecture.nature) : Textes.Envoi.malgreTout(voulu?.1.jour?.mois ?? espace.aujourdhui.mois)) {
                    Task { await espace.trancher(paiement) }
                }
                .buttonStyle(BoutonSecond(large: true))
            }
        }
    }
}

private struct PanneauInconnu: View {
    let espace: Espace
    let lecture: Lecture

    var body: some View {
        PanneauBas {
            TitreLu(nom: lecture.fournisseur ?? Textes.Factures.nom(lecture.nature), montant: lecture.montant?.complet, sous: Textes.Envoi.pasDansLaListe(lecture.nature))
        } boutons: {
            CoteACote {
                Button(Textes.TicketCarte.reprendre) { espace.reprendrePhoto() }.buttonStyle(BoutonSecond())
                Button(Textes.Envoi.garder) { Task { await espace.trancher(nil) } }.buttonStyle(BoutonPrincipal())
            }
        }
    }
}

// MARK: Ça n'a pas marché

private struct PanneauRefus: View {
    let espace: Espace
    let refus: Envoi.Refus

    var body: some View {
        PanneauBas {
            VStack(alignment: .leading, spacing: 5) {
                TitrePanneau(Textes.Envoi.refus(refus))
                Text(Textes.Envoi.refusSuite(refus)).texte(15.5, .regular, .encreDouce).lineSpacing(2)
            }
        } boutons: {
            if let g = espace.gesteVise, g.genre == .fichier {
                Button(Textes.Bilan.choisir) {
                    espace.eteindre()
                    espace.choisir(.fichiers, pour: .geste(g.id))
                }
                .buttonStyle(BoutonPrincipal())
            } else {
                Button(Textes.Envoi.reprendre) { espace.reprendrePhoto() }.buttonStyle(BoutonPrincipal())
            }
        }
    }
}

private struct PanneauCoupe: View {
    let espace: Espace
    @Environment(\.openURL) private var ouvrir

    var body: some View {
        PanneauBas {
            VStack(alignment: .leading, spacing: 5) {
                TitrePanneau(Textes.Envoi.appareil)
                Text(Textes.Envoi.cameraPourquoi).texte(15.5, .regular, .encreDouce).lineSpacing(2)
            }
        } boutons: {
            CoteACote {
                Button(Textes.Factures.autrement) {
                    let but = espace.prise.but
                    espace.eteindre()
                    espace.montrer(.autrement(but))
                }
                .buttonStyle(BoutonSecond())
                Button(Textes.Envoi.camera) {
                    if let reglages = URL(string: UIApplication.openSettingsURLString) { ouvrir(reglages) }
                }
                .buttonStyle(BoutonPrincipal())
            }
        }
    }
}
