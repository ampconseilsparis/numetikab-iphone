import Noyau
import SwiftUI

/// Entrer dans l'application : une adresse, un code, puis « c'est bien vous ? ».
struct ScenePorte: View {
    let espace: Espace

    var body: some View {
        Group {
            switch espace.porte {
            case .mail: PanneauMail(espace: espace)
            case .code(let adresse): PanneauCode(espace: espace, adresse: adresse)
            case .confirmer: CestVous(espace: espace)
            case .fermee: PanneauFermee(cabinet: espace.fermePar)
            case .miseAJour: PanneauMiseAJour()
            case .ouverte: EmptyView()
            }
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

// MARK: L'adresse

private struct PanneauMail: View {
    @Bindable var espace: Espace
    @FocusState private var ecrit: Bool

    var body: some View {
        PanneauBas {
            Text(Textes.Acces.mail).texte(15, .semibold, .encreDouce).padding(.bottom, 9).accessibilityHidden(true)
            TextField(Textes.Acces.mail, text: $espace.mail, prompt: Text(Textes.Acces.exemple).foregroundStyle(Color.chevron))
                .texte(18, .medium, .encre)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.continue)
                .focused($ecrit)
                .accessibilityLabel(Textes.Acces.mail)
                .onSubmit { Task { await espace.recevoirCode() } }
                .padding(.horizontal, 17)
                .frame(minHeight: 58)
                .encadre(ecrit)
        } boutons: {
            Button(Textes.Acces.recevoir) { Task { await espace.recevoirCode() } }
                .buttonStyle(BoutonPrincipal())
                .disabled(!espace.mailValable || espace.occupe)
        }
        .onAppear { ecrit = !espace.fige }
    }
}

extension View {
    /// Le cadre d'un champ : bleu quand on écrit dedans.
    func encadre(_ actif: Bool, faux: Bool = false) -> some View {
        background(Color.fond, in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(faux ? Color.ambre : actif ? .violetFonce : .bordure, lineWidth: actif || faux ? 2 : 1.5) }
    }
}

// MARK: Le code

private struct PanneauCode: View {
    @Bindable var espace: Espace
    let adresse: String
    @FocusState private var ecrit: Bool

    var body: some View {
        PanneauBas {
            Text(Textes.Acces.code).texte(15, .semibold, .encreDouce).padding(.bottom, 9).accessibilityHidden(true)
            cases
            Text(Textes.Acces.valable).texte(14.5, .regular, .gris).padding(.top, 10)
        } boutons: {
            CoteACote {
                Button(Textes.Acces.autreAdresse) { espace.changerAdresse() }.buttonStyle(BoutonLien()).frame(maxWidth: .infinity)
                Button(Textes.Acces.renvoyer) { Task { await espace.renvoyerCode(adresse) } }.buttonStyle(BoutonLien()).frame(maxWidth: .infinity)
            }
            .disabled(espace.occupe)
        }
        .onAppear { ecrit = !espace.fige }
    }

    /// Un seul champ derrière six cases : le code reçu par mail se pose d'un coup.
    private var cases: some View {
        let chiffres = Array(espace.code), faux = espace.refus != nil && chiffres.isEmpty
        return HStack(spacing: 8) {
            ForEach(0..<6, id: \.self) { i in
                let ici = i == chiffres.count && ecrit
                Text(i < chiffres.count ? String(chiffres[i]) : "")
                    .font(.titre(24))
                    .foregroundStyle(Color.encre)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .encadre(ici, faux: faux)
            }
        }
        .accessibilityHidden(true)
        .overlay {
            TextField(Textes.Acces.code, text: $espace.code, prompt: Text(verbatim: ""))
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .foregroundStyle(.clear)
                .tint(.clear)
                .focused($ecrit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
                .onTapGesture { ecrit = true }
                .accessibilityLabel(Textes.Acces.code)
        }
        .onChange(of: espace.code) {
            let propre = String(espace.code.filter { ("0"..."9").contains($0) }.prefix(6))
            if propre != espace.code { espace.code = propre }
            if propre.count == 6 { Task { await espace.essayerCode() } }
        }
        .modifier(Secousse(coups: faux ? 1 : 0, calme: espace.fige))
    }
}

/// Le code est faux : les cases disent non de la tête.
private struct Secousse: ViewModifier {
    let coups: Int
    let calme: Bool

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: calme ? 0 : coups) { vue, x in
            vue.offset(x: coups == 0 ? 0 : x)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(-9, duration: 0.07)
                CubicKeyframe(8, duration: 0.08)
                CubicKeyframe(-5, duration: 0.08)
                CubicKeyframe(0, duration: 0.09)
            }
        }
    }
}

// MARK: C'est bien vous ?

private struct CestVous: View {
    let espace: Espace

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 20).frame(maxHeight: 154)
            if let accueil = espace.accueil { CartePersonne(accueil: accueil, societe: espace.societe).transition(.offset(y: 24).combined(with: .opacity)) }
            Spacer(minLength: 20)
            if let accueil = espace.accueil {
                Text(Textes.Acces.ouvert(par: accueil.cabinet.nom)).texte(14.5, .regular, .brume).multilineTextAlignment(.center).padding(.bottom, 14)
            }
            Button { Task { await espace.entrer() } } label: {
                Label(Textes.Acces.entrer(espace.services.moyen), systemImage: icone.rawValue)
            }
            .buttonStyle(BoutonPrincipal(clair: true))
            .disabled(espace.occupe)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        // Qui revient n'a rien à toucher : son visage suffit.
        .task { if espace.revient { await espace.entrer() } }
    }

    private var icone: Icone {
        switch espace.services.moyen {
        case .visage: .visage
        case .doigt: .doigt
        case .code: .cadenas
        }
    }
}

/// Son nom et sa société, tels que le cabinet les a écrits.
private struct CartePersonne: View {
    let accueil: Accueil
    let societe: Societe?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(accueil.personne.entier).font(.custom("Montserrat-Bold", fixedSize: 20)).foregroundStyle(Color.encre).surligne(true)
            if let societe { Text(societe.nom).font(.system(size: 16, weight: .medium)).foregroundStyle(Color.encre).surligne(true).padding(.top, 9) }
            Spacer(minLength: 12)
            Pointilles().stroke(Color(0xB9C5DE), style: StrokeStyle(lineWidth: 1, dash: [3, 2.5])).frame(height: 1).padding(.bottom, 13)
            VStack(alignment: .leading, spacing: 5) {
                if let annee = accueil.personne.depuis { Text(Textes.Acces.depuis(annee)) }
                Text(Textes.Acces.suivie(par: accueil.cabinet.collaborateur))
            }
            .font(.system(size: 14.5))
            .foregroundStyle(Color.encreDouce)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(24)
        .frame(width: 247, height: 190, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [.white, Color(0xF4F7FD)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.42), radius: 16, y: 12)
        }
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .combine)
    }
}

// MARK: La porte est fermée

private struct PanneauFermee: View {
    let cabinet: String

    var body: some View {
        PanneauBas {
            VStack(alignment: .leading, spacing: 5) {
                TitrePanneau(Textes.Acces.ferme)
                Text(Textes.Acces.rouvrir(cabinet)).texte(15.5, .regular, .encreDouce).lineSpacing(2)
            }
            .padding(.bottom, 14)
        } boutons: {}
    }
}

private struct PanneauMiseAJour: View {
    @Environment(\.openURL) private var ouvrir

    var body: some View {
        PanneauBas {
            Text(Textes.Acces.miseAJourPourquoi).texte(15.5, .regular, .encreDouce).lineSpacing(2)
        } boutons: {
            Button(Textes.Acces.miseAJour) { ouvrir(Adresses.boutique) }.buttonStyle(BoutonPrincipal())
        }
    }
}
