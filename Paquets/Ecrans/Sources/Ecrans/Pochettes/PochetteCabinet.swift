import Noyau
import SwiftUI

/// La question du mois, les échanges, et un champ pour écrire qui reste au-dessus du clavier.
struct PochetteCabinet: View {
    @Bindable var espace: Espace
    @FocusState private var ecrit: Bool

    var body: some View {
        // Le champ est sous la conversation, pas devant : quand il grandit, la dernière bulle reste entière.
        VStack(spacing: 0) {
            ScrollViewReader { lecteur in
                // Une question l'attend : on commence par elle. Sinon, par la dernière réponse.
                Defile(depart: espace.mois?.questionOuverte == true && espace.nonLus == 0 ? .top : .bottom, tient: .bottom) {
                    VStack(spacing: 12) {
                        enTete
                        Spacer(minLength: 0)
                        echanges
                        Color.clear.frame(height: 1).id("fin")
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 8)
                }
                .onChange(of: espace.messages.last) { descendre(lecteur) }
                .onChange(of: espace.attendReponse) { descendre(lecteur) }
                .onChange(of: ecrit) { if ecrit { descendre(lecteur) } }
            }
            VStack(spacing: 10) {
                if !espace.idees.isEmpty, !ecrit { idees }
                champ
            }
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
        .onChange(of: espace.decouvre, initial: true) { espace.voirReponses() }
    }

    /// La nouvelle bulle prend d'abord sa place, puis on descend jusqu'au bout.
    private func descendre(_ lecteur: ScrollViewProxy) {
        Task {
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(espace.mouvement(.glisse)) { lecteur.scrollTo("fin", anchor: .bottom) }
        }
    }

    @ViewBuilder private var enTete: some View {
        if let question = espace.mois?.question { CarteQuestion(question: question) { espace.repondre(question: $0) } }
        if espace.voitTout, let e = espace.equipe {
            Carte {
                LigneGenre(genre: .equipe, nom: Textes.Accueil.equipe, sous: Textes.Accueil.equipeSous(e.salaries.count, e.mois, envoyees: e.envoyees != nil)) { espace.ouvrir(.equipe) }
            }
        }
    }

    @ViewBuilder private var echanges: some View {
        if espace.messages.isEmpty, espace.etat == .pret {
            CarteVide(titre: Textes.Questions.videTitre(espace.collaborateur), texte: Textes.Questions.vide)
        }
        ForEach(espace.messages) { m in
            BulleMessage(message: m, collaborateur: espace.collaborateur) { espace.eclairer(.courrier(m.id)) }
                .id(m.id)
                .transition(.offset(y: 14).combined(with: .opacity))
        }
        if espace.attendReponse { BulleAttente(calme: espace.fige) }
    }

    // MARK: Écrire

    /// Des questions toutes prêtes : un doigt suffit.
    private var idees: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(espace.idees, id: \.self) { phrase in
                    Button(Typo.afficher(phrase)) { Task { await espace.demander(phrase) } }.buttonStyle(BoutonPhrase())
                }
            }
            .padding(.horizontal, 14)
        }
        .scrollIndicators(.hidden)
    }

    private var champ: some View {
        HStack(alignment: .bottom, spacing: 4) {
            TextField(Textes.Questions.champ, text: $espace.question, prompt: Text(Textes.Questions.champ).foregroundStyle(Color.gris), axis: .vertical)
                .texte(17, .regular, .encre)
                .lineLimit(1...4)
                .focused($ecrit)
                .submitLabel(.send)
                .accessibilityLabel(Textes.Questions.champ)
                .padding(.leading, 20)
                .padding(.vertical, 17)
            Button { envoyer() } label: {
                Image(systemName: Icone.envoyer.rawValue).font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(Color.encre, in: .circle)
                    .padding(5)
                    .contentShape(.circle)
            }
            .buttonStyle(BoutonDoux())
            .accessibilityLabel(Textes.Questions.maintenant)
        }
        .frame(minHeight: 56)
        .background(.white, in: .rect(cornerRadius: 28))
        .padding(.horizontal, 14)
        .onChange(of: espace.question) {
            // La touche « envoyer » du clavier pose une ligne : on l'envoie à la place.
            if espace.question.hasSuffix("\n") { envoyer() }
        }
    }

    private func envoyer() {
        let texte = espace.question
        guard !texte.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return ecrit = true }
        ecrit = false
        Task { await espace.demander(texte) }
    }
}

// MARK: La question du mois

/// Un paiement que le cabinet ne sait pas classer : une question, ses réponses en gros boutons.
private struct CarteQuestion: View {
    let question: Question
    let repondre: (String?) -> Void
    @Environment(\.dynamicTypeSize) private var taille

    var body: some View {
        Carte {
            if let reponse = question.reponse {
                DeuxBouts {
                    NomEtSous(nom: question.court, sous: reponse)
                } droite: {
                    Button(Textes.changer) { repondre(nil) }.buttonStyle(BoutonLien())
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            } else {
                VStack(alignment: .leading, spacing: 13) {
                    Text(Typo.afficher(question.texte)).texte(18, .semibold, .encre).lineSpacing(2)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: taille.isAccessibilitySize ? 1 : 2), spacing: 8) {
                        ForEach(question.choix, id: \.self) { c in
                            Button(Typo.afficher(c)) { repondre(c) }.buttonStyle(BoutonReponse())
                        }
                    }
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 16)
            }
        }
    }
}

private struct BoutonReponse: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .texte(16.5, .semibold, .encre)
            .multilineTextAlignment(.center)
            // « Un remboursement » rapetisse au lieu de se couper.
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(Color(0xE9ECF5), in: .rect(cornerRadius: 15))
            .contentShape(.rect(cornerRadius: 15))
            .enfonce(configuration.isPressed)
    }
}

private struct BoutonPhrase: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .texte(15.5, .medium, .encre)
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(.white, in: .capsule)
            .contentShape(.capsule)
            .enfonce(configuration.isPressed)
    }
}

// MARK: Les bulles

private struct BulleMessage: View {
    let message: Message
    let collaborateur: String
    let ouvrir: () -> Void

    var body: some View {
        if message.auteur == .client {
            VStack(alignment: .trailing, spacing: 0) {
                if let c = message.courrier {
                    Button(action: ouvrir) { PetitCourrier(courrier: c) }.buttonStyle(BoutonDoux()).accessibilityLabel(Textes.Questions.photo(c))
                }
                if !message.texte.isEmpty {
                    Text(Typo.afficher(message.texte)).texte(16, .medium, .white).lineSpacing(2)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(Color.encre, in: Self.bulle(client: true, sousImage: message.courrier != nil))
                }
            }
            .padding(.leading, 56)
            .frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            HStack(alignment: .bottom, spacing: 8) {
                Auteur(robot: message.auteur == .robot, initiale: Textes.initiale(collaborateur))
                // Sans texte : le robot ne sait pas, la question est chez la personne qui suit le dossier.
                let sait = !message.texte.isEmpty
                VStack(alignment: .leading, spacing: 4) {
                    Text(sait ? Typo.afficher(message.texte) : Textes.Questions.parti(collaborateur)).texte(16, .semibold, .encre)
                    if let d = message.detail { Text(Typo.afficher(d)).texte(16, .regular, .encreDouce).lineSpacing(3) }
                    if let s = sait ? message.source : Textes.Questions.ici { Text(Typo.afficher(s)).texte(13.5, .regular, .gris) }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background {
                    Self.bulle(client: false).fill(.white).shadow(color: Color(0x14235A).opacity(0.1), radius: 10, y: 7)
                }
                Spacer(minLength: 34)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private static func bulle(client: Bool, sousImage: Bool = false) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: client ? 22 : 6, bottomTrailingRadius: client ? 6 : 22, topTrailingRadius: sousImage ? 6 : 22)
    }
}

private struct Auteur: View {
    let robot: Bool
    let initiale: String

    var body: some View {
        ZStack {
            Circle().fill(robot ? Color.nuit : .violetFonce)
            if robot {
                HStack(spacing: 5) { ForEach(0..<2, id: \.self) { _ in Capsule().fill(Color.menthe).frame(width: 3.5, height: 9) } }
            } else {
                Text(initiale).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
            }
        }
        .frame(width: 32, height: 32)
        .accessibilityHidden(true)
    }
}

/// Le haut du courrier photographié, comme il apparaît dans la conversation.
private struct PetitCourrier: View {
    let courrier: Courrier

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(courrier.expediteur).font(.system(size: 12.5, weight: .medium))
            Text(courrier.objet).font(.system(size: 14.5, weight: .semibold))
            Pointilles().stroke(Color(0xB9C5DE), style: StrokeStyle(lineWidth: 1, dash: [3, 2.5])).frame(height: 1)
            HStack {
                Text(courrier.sujet).font(.system(size: 12.5))
                Spacer(minLength: 8)
                if let m = courrier.montant { Text(m.rond).font(.system(size: 13, weight: .semibold)) }
            }
        }
        .foregroundStyle(Color.encre)
        .padding(16)
        .frame(width: 214)
        .background(.white, in: .rect(cornerRadius: 13))
        .padding(7)
        .background(Color.encre, in: .rect(cornerRadius: 20))
        .padding(.bottom, 4)
    }
}

/// Trois points qui respirent, le temps que le robot regarde.
private struct BulleAttente: View {
    let calme: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Auteur(robot: true, initiale: "")
            TimelineView(.animation(minimumInterval: 1 / 20, paused: calme)) { instant in
                let t = calme ? 0 : instant.date.timeIntervalSinceReferenceDate
                HStack(spacing: 5) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle().fill(Color.violet).frame(width: 7, height: 7).opacity(0.35 + 0.65 * abs(sin(t * 3 - Double(i) * 0.7)))
                    }
                }
                .padding(.horizontal, 18)
                .frame(height: 44)
                .background(.white, in: .rect(cornerRadius: 20))
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Textes.Questions.prepare)
    }
}
