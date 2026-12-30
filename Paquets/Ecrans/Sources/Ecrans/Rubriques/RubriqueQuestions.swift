import Noyau
import SwiftUI

/// Une question, sa réponse, et d'où elle vient.
struct RubriqueQuestions: View {
    @Bindable var espace: Espace
    @FocusState private var ecrit: Bool

    var body: some View {
        ScrollViewReader { lecteur in
            ScrollView {
                VStack(spacing: 14) {
                    if espace.messages.isEmpty {
                        CarteVide(titre: Textes.Questions.videTitre(espace.collaborateur), texte: Textes.Questions.vide)
                    }
                    ForEach(espace.messages) { m in
                        BulleMessage(message: m, collaborateur: espace.collaborateur) { espace.eclairer(.courrier(m.id)) }
                            .id(m.id)
                            .transition(.offset(y: 14).combined(with: .opacity))
                    }
                    if espace.attendReponse { BulleAttente(calme: espace.fige) }
                    ForEach(espace.idees, id: \.self) { idee in
                        Button(Typo.afficher(idee)) { Task { await espace.demander(idee) } }
                            .buttonStyle(BoutonIdee())
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    Color.clear.frame(height: 1).id("fin")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 18)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom)
            .onChange(of: espace.messages.last) { withAnimation(espace.mouvement(.glisse)) { lecteur.scrollTo("fin", anchor: .bottom) } }
        }
        .bas {
            HStack(alignment: .bottom, spacing: 9) {
                TextField(Textes.Questions.champ, text: $espace.question, prompt: Text(Textes.Questions.champ).foregroundStyle(Color.gris), axis: .vertical)
                    .texte(16.5, .regular, .encre)
                    .lineLimit(1...4)
                    .focused($ecrit)
                    .submitLabel(.send)
                    .accessibilityLabel(Textes.Questions.champ)
                    .padding(.horizontal, 17)
                    .padding(.vertical, 14)
                    .frame(minHeight: 56)
                    .background(.white, in: .rect(cornerRadius: 19))
                    .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(ecrit ? Color.violetFonce : .bordure, lineWidth: 1.5) }
                Button { envoyer() } label: {
                    Image(systemName: Icone.envoyer.rawValue).font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(Color.marine, in: .rect(cornerRadius: 19))
                }
                .buttonStyle(BoutonDoux())
                .accessibilityLabel(Textes.Questions.maintenant)
            }
            .onChange(of: espace.question) {
                // La touche « envoyer » du clavier pose une ligne : on l'envoie à la place.
                if espace.question.hasSuffix("\n") { envoyer() }
            }
        }
    }

    private func envoyer() {
        let texte = espace.question
        guard !texte.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return ecrit = true }
        ecrit = false
        Task { await espace.demander(texte) }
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
                        .background(Color.marine, in: Self.bulle(client: true, sousImage: message.courrier != nil))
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
        UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: client ? 20 : 6, bottomTrailingRadius: client ? 6 : 20, topTrailingRadius: sousImage ? 6 : 20)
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
        .background(Color.marine, in: .rect(cornerRadius: 20))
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

private struct BoutonIdee: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .texte(15.5, .medium, .marine)
            .multilineTextAlignment(.trailing)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .frame(minHeight: 44)
            .background(.white, in: .rect(cornerRadius: 22))
            .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(Color.bordure, lineWidth: 1.5) }
            .enfonce(configuration.isPressed)
    }
}
