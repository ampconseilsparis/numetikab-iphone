import Noyau
import SwiftUI

/// Une carte. La même, petite au-dessus du quai puis grande au milieu de l'écran : son dessin grandit avec elle.
struct CarteAFaire: View {
    let espace: Espace
    let carte: AFaire
    let m: Mesures
    let grande: Bool
    /// Les rangées de réponses sous la carte de devant : celles de derrière prennent sa taille.
    var rangees: Int?
    /// Devant, elle est blanche et se lit. Derrière, on n'en voit que le bord.
    var devant = true
    /// De combien elle penche vers « oui » ou vers « non » : le tampon apparaît.
    var penche: CGFloat = 0
    @State private var hautDuTexte: CGFloat = 150

    var body: some View {
        let mots = MotsDeCarte(carte, espace), r = place, forme = RoundedRectangle(cornerRadius: grande ? 34 : 25)
        ZStack(alignment: .topLeading) {
            devant ? Color.white : carte.habit.ciel
            dessin(r)
            petits(mots).opacity(devant && !grande ? 1 : 0).allowsHitTesting(devant && !grande).accessibilityHidden(grande)
        }
        .frame(width: r.width, height: r.height, alignment: .topLeading)
        .overlay(alignment: .bottomLeading) {
            grands(mots)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { hautDuTexte = $0 }
                .opacity(grande ? 1 : 0)
                .accessibilityHidden(!grande)
        }
        .overlay(alignment: .top) { if grande { tampons(mots) } }
        .clipShape(forme)
        .background { forme.fill(.white).shadow(color: Color(0x0A0410).opacity(0.32), radius: 14, y: 10) }
    }

    private var place: CGRect { grande ? m.grande(m.reponses(rangees ?? carte.rangees)) : m.petite }

    // MARK: Le dessin

    private func dessin(_ r: CGRect) -> some View {
        // Dessiné une fois en grand, puis réduit : il grandit sans que ses lettres sautent.
        let g = m.grande(m.reponses(carte.rangees)), marge: CGFloat = m.court ? 22 : 32
        let cote = DessinCarte.cote(carte, dans: CGSize(width: g.width - 36, height: g.height - hautDuTexte - marge))
        let vignette: CGFloat = m.etroit ? 58 : 64, petit = DessinCarte.cote(carte, dans: CGSize(width: vignette - 9, height: vignette - 9))
        let l = grande ? r.width : vignette, h = grande ? max(60, r.height - hautDuTexte) : vignette
        return RoundedRectangle(cornerRadius: grande ? 0 : 17).fill(carte.habit.ciel)
            .frame(width: l, height: h)
            .overlay { DessinCarte(carte, cote: cote).fixedSize().scaleEffect(grande ? 1 : petit / cote) }
            .offset(x: grande ? 0 : 11, y: grande ? 0 : (r.height - vignette) / 2)
    }

    // MARK: Petite

    private func petits(_ mots: MotsDeCarte) -> some View {
        HStack(spacing: m.etroit ? 9 : 12) {
            Color.clear.frame(width: m.etroit ? 58 : 64)
            VStack(alignment: .leading, spacing: 2) {
                NomDeCarte(petitTitre(mots), etroit: m.etroit)
                if !mots.mini.isEmpty { sousLeTitre(Text(Typo.afficher(mots.mini)), m.etroit ? 14 : 15) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { espace.aller(.cartes) }
            Button(mots.bouton) { agir(mots) }
                .buttonStyle(BoutonDePetiteCarte(fort: mots.ouvre, etroit: m.etroit))
        }
        .padding(.horizontal, 11)
        .frame(width: m.petite.width, height: m.petite.height)
        .dynamicTypeSize(...(.accessibility1))
    }

    /// Une ligne suffit presque toujours. Ce que le cabinet a écrit lui-même en prend deux.
    private func sousLeTitre(_ mots: Text, _ taille: CGFloat) -> some View {
        ViewThatFits(in: .horizontal) {
            mots.texte(taille, .regular, .gris).lineLimit(1)
            mots.texte(taille - 1, .regular, .gris).lineLimit(1)
            mots.texte(taille - 1, .regular, .gris).lineLimit(2).minimumScaleFactor(0.85)
        }
    }

    /// Une seule touche. Sans le droit de dire non, il remet seulement à plus tard.
    private func agir(_ mots: MotsDeCarte) {
        if mots.ouvre { espace.ouvrir(carte) } else if espace.peutDireNon(carte) { espace.refuser(carte) } else { espace.plusTard(carte) }
    }

    /// La question entière ne tient pas sur une ligne : la petite carte la résume.
    private func petitTitre(_ mots: MotsDeCarte) -> String {
        if case .question = carte.quoi { Textes.Accueil.cEtaitPourQuoi } else { mots.titre }
    }

    // MARK: Grande

    private func grands(_ mots: MotsDeCarte) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Typo.afficher(mots.titre)).gros(m.etroit || mots.titre.count > 28 ? 25 : 29, .encre).lineLimit(4).minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            // Ce que le cabinet explique prend la place qu'il faut : c'est le dessin qui se réduit.
            if !mots.sous.isEmpty { Text(Typo.afficher(mots.sous)).texte(16.5, .regular, .gris).lineLimit(6).minimumScaleFactor(0.8).padding(.top, 5) }
            if let montant = mots.montant {
                Text(montant).gros(m.court ? 40 : 46, .encre).monospacedDigit().lineLimit(1).minimumScaleFactor(0.4).padding(.top, m.court ? 7 : 11)
            }
            if !mots.paiements.isEmpty { vignettes(mots.paiements).padding(.top, 13) }
        }
        .dynamicTypeSize(...(.accessibility2))
        .padding(.horizontal, m.court ? 22 : 24)
        .padding(.top, m.court ? 14 : 18)
        .padding(.bottom, m.court ? 16 : 21)
        .frame(width: m.grande(0).width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    /// Trois au plus : au dos de la carte, elles y sont toutes.
    private func vignettes(_ tous: [Paiement]) -> some View {
        HStack(spacing: 8) {
            ForEach(tous.prefix(3)) { p in
                VStack(spacing: 1) {
                    if let jour = p.jour { Text(jour.court).texte(15, .regular, .encre) }
                    if let montant = p.montant { Text(montant.complet).texte(17, .bold, .encre).monospacedDigit() }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .padding(.horizontal, 4)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity)
                .background(carte.habit.ciel, in: .rect(cornerRadius: 14))
            }
        }
    }

    // MARK: Oui, non

    private func tampons(_ mots: MotsDeCarte) -> some View {
        HStack(alignment: .top) {
            tampon(mots.oui, Color(0x0B7A4B), angle: -9, vu: penche)
            Spacer(minLength: 0)
            tampon(mots.non, Color(0xB3261A), angle: 9, vu: -penche)
        }
        .padding(.horizontal, 20)
        .padding(.top, 30)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func tampon(_ texte: String, _ couleur: Color, angle: Double, vu: CGFloat) -> some View {
        Text(texte).gros(22, couleur).lineLimit(1).minimumScaleFactor(0.5)
            .dynamicTypeSize(...(.xLarge))
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(.white, in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(couleur, lineWidth: 4) }
            .shadow(color: Color(0x0A0414).opacity(0.22), radius: 9, y: 6)
            .rotationEffect(.degrees(angle))
            .opacity(min(1, max(0, Double(vu - 24) / 70)))
    }
}

extension AFaire {
    /// Une question se répond avec un gros bouton par réponse, deux par rangée.
    var rangees: Int { if case .question(let q) = quoi { max(1, (q.choix.count + 1) / 2) } else { 1 } }
    /// Chez qui il manque un papier.
    var chez: Fournisseur? { if case .papiers(let f) = quoi { f } else { nil } }
    var estQuestion: Bool { if case .question = quoi { true } else { false } }
}

/// Le nom en haut d'une petite carte. Il tient sur une ligne, quitte à se serrer un peu. Vraiment long, il en prend deux.
struct NomDeCarte: View {
    private let mots: Text
    private let taille: CGFloat

    init(_ nom: String, etroit: Bool) {
        mots = Text(Typo.afficher(nom))
        taille = etroit ? 16 : 17.5
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            mots.texte(taille, .bold, .encre).lineLimit(1)
            mots.texte(taille - 2, .bold, .encre).lineLimit(1)
            mots.texte(taille - 2, .bold, .encre).lineLimit(2).minimumScaleFactor(0.8)
        }
    }
}

/// Le bouton de la petite carte : foncé quand il ouvre, gris quand il dit non.
struct BoutonDePetiteCarte: ButtonStyle {
    let fort: Bool
    let etroit: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .texte(etroit ? 14.5 : 15.5, .semibold, fort ? .white : Color(0x10193A))
            .dynamicTypeSize(...(.xLarge))
            .multilineTextAlignment(.center)
            .lineLimit(fort ? 1 : 2)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, fort ? (etroit ? 13 : 18) : 4)
            .frame(width: fort ? nil : etroit ? 70 : 78, height: fort ? 48 : 54)
            .background(fort ? Color(0x10193A) : Color(0xE9ECF5), in: .rect(cornerRadius: 16))
            .fixedSize(horizontal: fort, vertical: true)
            .contentShape(.rect(cornerRadius: 16))
            .enfonce(configuration.isPressed)
    }
}
