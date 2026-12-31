import Noyau
import Robot
import SwiftUI

/// Ce qu'il reste à faire : une petite carte au-dessus du quai, qui s'ouvre en grand. Les deux suivantes dépassent derrière.
struct JeuDeCartes: View {
    let espace: Espace
    let m: Mesures
    /// Une carte vient d'arriver quelque part.
    let arrive: (Sort) -> Void
    /// De combien le doigt a tiré la carte de devant.
    @GestureState(resetTransaction: Transaction(animation: .bref)) private var doigt = CGSize.zero
    /// La carte qu'il tient : la suivante ne bouge pas à sa place.
    @State private var tenue: AFaire.ID?
    /// Où elle était quand il l'a lâchée, et où elle doit partir.
    @State private var lachee = CGSize.zero
    @State private var part: Sort?
    @State private var enVol: [CarteEnVol] = []
    /// Ce qui était au dos : il s'y lit encore pendant que la carte se retourne.
    @State private var dernierDos: Dos?
    @Environment(\.accessibilityReduceMotion) private var calme

    private var grandes: Bool { espace.vue == .cartes }

    var body: some View {
        let toutes = cartes
        ZStack(alignment: .topLeading) {
            if espace.vue == .photo, espace.pagesEnMain {
                CarteSuite(espace: espace, m: m).transition(.opacity.combined(with: .offset(y: 30)))
            } else if espace.moisFini, espace.vue != .cartes {
                CarteFinie(espace: espace, m: m).transition(.opacity.combined(with: .offset(y: 40)))
            } else if !ailleurs {
                ForEach(Array(toutes.prefix(3).enumerated()), id: \.element.id) { rang, c in posee(c, rang, sur: toutes) }
            }
            if let c = toutes.first, grandes, espace.dos == nil { reponses(c).transition(.opacity.combined(with: .offset(y: 18))) }
            ForEach(enVol) { v in
                CarteQuiPart(espace: espace, vol: v, m: m) { finir(v) }
            }
        }
        .frame(width: m.ecran.width, height: m.ecran.height, alignment: .topLeading)
        .onChange(of: Devant(vue: espace.vue, carte: toutes.first)) { avant, _ in partir(avant) }
        .onChange(of: espace.dos, initial: true) { if let dos = espace.dos { dernierDos = dos } }
    }

    // MARK: Quelles cartes

    /// Il montre un papier de l'année, un courrier ou son stock : les cartes du mois attendent.
    private var ailleurs: Bool {
        guard espace.vue == .photo else { return false }
        if case .papier = espace.prise.but { return false }
        return true
    }

    private var cartes: [AFaire] {
        let jeu = espace.jeu
        let devant = espace.vue == .photo ? espace.carteDevant : espace.dos.flatMap { carte(de: $0, dans: jeu) }
        guard let devant, devant.id != jeu.first?.id || espace.vue == .photo else { return jeu }
        return [devant] + jeu.filter { $0.id != devant.id }
    }

    /// Celle dont on lit le dos. Un papier déjà promis n'est plus dans le jeu : sa carte revient.
    private func carte(de dos: Dos, dans jeu: [AFaire]) -> AFaire? {
        switch dos {
        case .lesquelles(let id): return jeu.first { $0.chez?.id == id }
        case .pourquoi(let id):
            if let c = jeu.first(where: { c in c.chez?.paiements.contains { $0.id == id } == true }) { return c }
            guard let (f, p) = espace.fournisseur(de: id) else { return nil }
            var seule = f
            seule.paiements = [p]
            return AFaire(quoi: .papiers(seule))
        }
    }

    // MARK: Une carte posée

    @ViewBuilder private func posee(_ c: AFaire, _ rang: Int, sur toutes: [AFaire]) -> some View {
        // Celles de derrière ont la taille de celle de devant : elles ne dépassent qu'en haut.
        let rangees = toutes.first?.rangees ?? c.rangees, r = grandes ? m.grande(m.reponses(rangees)) : m.petite, devant = rang == 0
        let tire = devant && tenue == c.id ? deplacee(doigt, c) : .zero
        let recul: CGFloat = devant ? 0 : grandes ? (rang == 1 ? -13 : -24) : (rang == 1 ? -9 : -17)
        faces(c, rangees, devant: devant, penche: grandes && !c.estQuestion ? tire.width : 0)
            // Le dos est plus haut que l'endroit : les deux partent du même bord.
            .frame(width: r.width, height: r.height, alignment: .top)
            .scaleEffect(devant ? 1 : rang == 1 ? 0.945 : 0.89, anchor: .top)
            .rotationEffect(.degrees(grandes ? Double(tire.width) / 17 : 0))
            .offset(x: tire.width, y: tire.height + recul)
            .offset(x: r.minX, y: r.minY)
            .onTapGesture { if !grandes { espace.aller(.cartes) } }
            .gesture(glisser(c), isEnabled: devant && espace.dos == nil)
            .allowsHitTesting(devant)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(grandes ? Textes.Accueil.carte(1, sur: toutes.count) : "")
            .accessibilityAction(.escape) { if espace.dos == nil { espace.aller(.photo) } else { espace.retourner() } }
            .accessibilityHidden(!devant)
            .zIndex(-Double(rang))
            .transition(.asymmetric(insertion: .opacity, removal: .identity))
    }

    /// L'endroit et l'envers. À mi-tour, l'un remplace l'autre.
    private func faces(_ c: AFaire, _ rangees: Int, devant: Bool, penche: CGFloat) -> some View {
        let tournee = devant && grandes && espace.dos != nil, tour = espace.fige || calme ? nil : Animation.easeInOut(duration: 0.42)
        return ZStack(alignment: .top) {
            CarteAFaire(espace: espace, carte: c, m: m, grande: grandes, rangees: rangees, devant: devant, penche: penche)
                .opacity(tournee ? 0 : 1)
                .accessibilityHidden(tournee)
            if devant, grandes, let dos = espace.dos ?? dernierDos {
                DosDeCarte(espace: espace, dos: dos, m: m)
                    .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                    .opacity(tournee ? 1 : 0)
                    .allowsHitTesting(tournee)
                    .accessibilityHidden(!tournee)
            }
        }
        .animation(tour == nil ? nil : Animation.linear(duration: 0.001).delay(0.21), value: tournee)
        .rotation3DEffect(.degrees(tournee ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
        .animation(tour, value: tournee)
    }

    // MARK: Le doigt

    private func glisser(_ c: AFaire) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($doigt) { g, etat, _ in etat = g.translation }
            .onChanged { _ in if tenue != c.id { tenue = c.id } }
            .onEnded { g in lacher(g, c) }
    }

    /// Petite, elle ne fait que monter un peu. Une question ne se balaie pas : elle a plus de deux réponses.
    private func deplacee(_ d: CGSize, _ c: AFaire) -> CGSize {
        guard grandes else { return CGSize(width: 0, height: max(-46, min(8, d.height))) }
        if c.estQuestion { return CGSize(width: 0, height: max(0, d.height * 0.7)) }
        return CGSize(width: d.width, height: d.height * (d.height > 0 ? 0.7 : 0.2))
    }

    private func lacher(_ g: DragGesture.Value, _ c: AFaire) {
        let dx = g.translation.width, dy = g.translation.height
        guard grandes else {
            if dy < -22 { espace.aller(.cartes) }
            return
        }
        if dy > 90, dy > abs(dx) * 1.3 { return espace.aller(.photo) }
        guard !c.estQuestion, abs(dx) > 98 || (abs(g.velocity.width) > 700 && abs(dx) > 30) else { return }
        lachee = deplacee(g.translation, c)
        if dx > 0 { oui(c) } else { non(c) }
    }

    // MARK: Répondre

    private func oui(_ c: AFaire) {
        switch c.quoi {
        case .papiers(let f): repondre(f.nature == .releve ? nil : .rond) { espace.jeLai(c) }
        case .question: break
        case .lettre, .annee: espace.ouvrir(c)
        case .heures: repondre(.pochette(.cabinet)) { espace.envoyerHeures() }
        }
        lachee = .zero
    }

    private func non(_ c: AFaire) {
        switch c.quoi {
        case .papiers where espace.peutDireNon(c): espace.jeNeLaiPas(c)
        case .heures: espace.ouvrir(.equipe, dans: .cabinet)
        case .papiers, .question, .lettre, .annee: repondre(.gauche) { espace.plusTard(c) }
        }
        lachee = .zero
    }

    /// Dit où part la carte, puis répond. Si elle est encore devant, elle ne part pas.
    private func repondre(_ ou: Sort?, _ geste: () -> Void) {
        let avant = cartes.first
        part = ou
        geste()
        guard let avant, cartes.first != avant else {
            part = nil
            return
        }
        guard let ou, !espace.fige, !calme else { return }
        envoler(avant, vers: ou, grande: true)
    }

    // MARK: Elle s'en va

    /// La carte de devant a changé sans qu'il la touche : le papier est arrivé, ou la question est réglée.
    private func partir(_ avant: Devant) {
        defer { part = nil }
        guard part == nil, let c = avant.carte, avant.vue == espace.vue, espace.etat == .pret, !espace.fige, !calme else { return }
        guard avant.vue == .photo || avant.vue == .cartes, !espace.jeu.contains(where: { $0.id == c.id }), espace.carteDevant?.id != c.id else { return }
        envoler(c, vers: destin(c), grande: avant.vue == .cartes)
    }

    private func envoler(_ c: AFaire, vers ou: Sort, grande: Bool) { enVol.append(CarteEnVol(carte: c, grande: grande, de: lachee, vers: ou)) }

    private func destin(_ c: AFaire) -> Sort {
        switch c.quoi {
        case .papiers(let f):
            guard let p = f.paiements.first, let (_, maintenant) = espace.fournisseur(de: p.id) else { return .pochette(Pochette(f.nature)) }
            if maintenant.estExplique { return .gauche }
            return maintenant.etat == nil ? .rond : .pochette(Pochette(f.nature))
        case .question, .heures: return .pochette(.cabinet)
        case .lettre: return .pochette(.documents)
        case .annee: return .pochette(.achats)
        }
    }

    private func finir(_ v: CarteEnVol) {
        enVol.removeAll { $0.id == v.id }
        // Le papier qui part fait déjà sauter sa pochette.
        if v.vers == .rond || (v.vers != .gauche && espace.partance == nil) { arrive(v.vers) }
    }

    // MARK: Les réponses, sous la grande carte

    private func reponses(_ c: AFaire) -> some View {
        let mots = MotsDeCarte(c, espace), haut = m.reponses(c.rangees)
        return Group {
            if case .question(let q) = c.quoi {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible())], spacing: 9) {
                    ForEach(q.choix, id: \.self) { choix in
                        Button(Typo.afficher(choix)) { espace.repondre(question: choix) }
                            .buttonStyle(BoutonDeCarte(plein: true, haut: (haut - 9 * CGFloat(c.rangees - 1)) / CGFloat(c.rangees)))
                    }
                }
            } else {
                HStack(spacing: 9) {
                    Button(mots.non) { non(c) }.buttonStyle(BoutonDeCarte(plein: false))
                    Button(mots.oui) { oui(c) }.buttonStyle(BoutonDeCarte(plein: true))
                }
            }
        }
        .frame(width: m.ecran.width - 36, height: haut)
        .offset(x: 18, y: m.quai - 14 - haut)
    }
}

/// Ce qui est devant, et sur quel écran.
private struct Devant: Hashable {
    let vue: Vue
    let carte: AFaire?
}

/// Une réponse, sous le pouce : blanche pour « oui », cernée pour « non ».
private struct BoutonDeCarte: ButtonStyle {
    let plein: Bool
    var haut: CGFloat?

    func makeBody(configuration: Configuration) -> some View {
        // « Un remboursement » tient sur une ligne, un peu plus petit s'il le faut.
        ViewThatFits(in: .horizontal) {
            configuration.label.texte(haut == nil ? 18 : 17, .bold).lineLimit(1)
            configuration.label.texte(15.5, .bold).lineLimit(1)
            configuration.label.texte(16, .bold).lineLimit(2).minimumScaleFactor(0.7)
        }
        .foregroundStyle(plein ? Color(0x10193A) : .white)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: haut == nil ? .infinity : nil)
        .frame(height: haut)
        .background(plein ? Color.white : .black.opacity(0.16), in: .rect(cornerRadius: 22))
        .overlay { if !plein { RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.62), lineWidth: 2) } }
        .contentShape(.rect(cornerRadius: 22))
        .enfonce(configuration.isPressed)
    }
}

// MARK: Une carte qui s'en va

private struct CarteEnVol: Identifiable {
    let id = UUID()
    let carte: AFaire
    let grande: Bool
    let de: CGSize
    let vers: Sort
}

/// Elle rapetisse jusqu'à sa pochette, ou sort par la gauche.
private struct CarteQuiPart: View {
    let espace: Espace
    let vol: CarteEnVol
    let m: Mesures
    let fini: () -> Void
    @State private var partie = false

    var body: some View {
        let r = vol.grande ? m.grande(m.reponses(vol.carte.rangees)) : m.petite, bas = vol.vers != .gauche, a = arrivee(r)
        CarteAFaire(espace: espace, carte: vol.carte, m: m, grande: vol.grande)
            .opacity(partie && bas ? 0.2 : 1)
            .animation(.linear(duration: 0.12).delay(0.3), value: partie)
            .scaleEffect(partie && bas ? min(0.5, 60 / r.height) : 1)
            .rotationEffect(.degrees(partie ? (bas ? 0 : -14) : Double(vol.de.width) / 17))
            .offset(x: r.minX + (partie ? a.width : vol.de.width), y: r.minY + (partie ? a.height : vol.de.height))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task {
                let duree = bas ? 0.43 : 0.32
                withAnimation(.timingCurve(0.5, 0, 0.75, 0.5, duration: duree)) { partie = true }
                try? await Task.sleep(for: .seconds(duree))
                fini()
            }
    }

    private func arrivee(_ r: CGRect) -> CGSize {
        switch vol.vers {
        case .rond: CGSize(width: m.rond.x - r.midX, height: m.rond.y - r.midY)
        case .pochette(let p): CGSize(width: m.tuile(p).midX - r.midX, height: m.tuile(p).midY - r.midY)
        case .gauche: CGSize(width: -1.15 * r.width, height: 20)
        }
    }
}

// MARK: À la place des cartes

/// Un papier attend sa page suivante : « Froid Express, page 1 sur 3 ».
private struct CarteSuite: View {
    let espace: Espace
    let m: Mesures

    var body: some View {
        let photos = espace.prise.tas.last ?? [], pages = photos.flatMap(\.cliches).map(\.lecture), folio = pages.last?.folio
        // Celle qui se lit encore compte déjà : c'est la suivante.
        let numero = (folio?.numero ?? pages.count) + photos.count { $0.cliches.isEmpty }
        HStack(spacing: m.etroit ? 8 : 11) {
            VignettesPile(photos: photos, cote: m.etroit ? 58 : 64)
            VStack(alignment: .leading, spacing: 2) {
                nom(pages.compactMap(\.fournisseur).first ?? Textes.Factures.nom(pages.last?.nature ?? espace.natureVisee))
                Text(Textes.Accueil.page(numero, sur: folio?.sur)).texte(m.etroit ? 14 : 15, .regular, .gris).lineLimit(1).minimumScaleFactor(0.8)
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button { espace.effacerPile() } label: {
                Image(systemName: Icone.fermer.rawValue).font(.system(size: 14, weight: .bold)).foregroundStyle(Color.gris)
                    .frame(width: 44, height: 44)
                    .contentShape(.circle)
            }
            .buttonStyle(BoutonDuQuai())
            .padding(.horizontal, -9)
            .accessibilityLabel(Textes.Envoi.effacer(photos.count))
            Button(Textes.Accueil.cEstTout) { espace.terminer() }.buttonStyle(BoutonDePetiteCarte(fort: true, etroit: m.etroit))
        }
        .padding(.horizontal, 11)
        .frame(width: m.petite.width, height: m.petite.height)
        .background { RoundedRectangle(cornerRadius: 25).fill(.white).shadow(color: Color(0x0A0410).opacity(0.32), radius: 14, y: 10) }
        .dynamicTypeSize(...(.accessibility1))
        .offset(x: m.petite.minX, y: m.petite.minY)
    }

    /// Un nom tient sur une ligne, quitte à se serrer un peu. Vraiment long, il en prend deux.
    private func nom(_ mots: String) -> some View {
        let mots = Text(Typo.afficher(mots)), taille: CGFloat = m.etroit ? 16 : 17.5
        return ViewThatFits(in: .horizontal) {
            mots.texte(taille, .bold, .encre).lineLimit(1)
            mots.texte(taille - 2, .bold, .encre).lineLimit(1)
            mots.texte(taille - 2, .bold, .encre).lineLimit(2).minimumScaleFactor(0.8)
        }
    }
}

/// « Décembre est complet ». Le petit robot marche sur le bord de la carte, et un trait vert le suit.
private struct CarteFinie: View {
    let espace: Espace
    let m: Mesures
    @State private var marche = false
    @State private var arrivee = false
    @Environment(\.accessibilityReduceMotion) private var calme

    var body: some View {
        let mois = espace.mois?.mois ?? espace.aujourdhui.mois, haut: CGFloat = m.grandTexte ? 112 : 76, l = m.petite.width, la = marche || espace.fige || calme
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Textes.Accueil.moisComplet(mois)).texte(17.5, .bold, .encre)
                Text(Textes.Accueil.jePreviens(mois % 12 + 1)).texte(m.etroit ? 14 : 15, .regular, .gris)
            }
            .minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: Icone.coche.rawValue).font(.system(size: 19, weight: .heavy)).foregroundStyle(Color(0x06352B))
                .frame(width: 42, height: 42)
                .background(Color(0x2CCFAB), in: .circle)
                .accessibilityHidden(true)
        }
        .padding(.leading, 20)
        .padding(.trailing, 14)
        .frame(width: l, height: haut)
        .background { RoundedRectangle(cornerRadius: 23).fill(.white).shadow(color: Color(0x0A0410).opacity(0.32), radius: 14, y: 10) }
        .overlay(alignment: .topLeading) {
            UnevenRoundedRectangle(bottomLeadingRadius: 4, bottomTrailingRadius: 4).fill(Color(0x2CCFAB))
                .frame(width: la ? l - 46 : 0, height: 4)
                .offset(x: 23)
        }
        .overlay(alignment: .topLeading) {
            PetitRobot(roule: marche && !arrivee)
                .shadow(color: Color(0x0A0400).opacity(0.4), radius: 3, y: 4)
                .offset(x: la ? l - 66 : 14, y: -PetitRobot.taille.height + 1)
        }
        .dynamicTypeSize(...(.accessibility1))
        .accessibilityElement(children: .combine)
        .offset(x: m.petite.minX, y: m.quai - 14 - haut)
        .task {
            guard !espace.fige, !calme else { return }
            try? await Task.sleep(for: .seconds(0.35))
            withAnimation(.timingCurve(0.4, 0, 0.3, 1, duration: 2.8)) { marche = true }
            try? await Task.sleep(for: .seconds(2.8))
            arrivee = true
        }
    }
}
