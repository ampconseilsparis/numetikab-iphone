import Foundation
import Noyau
import SwiftUI

// Ce qu'il faut pour écrire, choisir et dater, dans Argent et dans Équipe.

/// Deux ou trois choix côte à côte. Celui qui est pris est foncé.
struct Segments<Valeur: Hashable>: View {
    let valeurs: [Valeur]
    @Binding var choisi: Valeur
    let nom: (Valeur) -> String

    var body: some View {
        CoteACote {
            ForEach(valeurs, id: \.self) { v in
                let la = v == choisi
                Button { choisi = v } label: {
                    Text(nom(v)).texte(15, .semibold).lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(la ? Color.white : .marine)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(la ? Color.marine : .bleuPale, in: .rect(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(la ? .isSelected : [])
            }
        }
    }
}

/// Un nom au-dessus, une case où écrire.
struct ChampTexte: View {
    let nom: String
    @Binding var texte: String
    var clavier = UIKeyboardType.default
    @FocusState private var ici: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(nom).texte(15, .semibold, .encreDouce).accessibilityHidden(true)
            TextField(nom, text: $texte, prompt: Text(verbatim: ""))
                .texte(17, .regular, .encre)
                .keyboardType(clavier)
                .textInputAutocapitalization(clavier == .emailAddress ? .never : .sentences)
                .autocorrectionDisabled(clavier == .emailAddress)
                .submitLabel(.done)
                .focused($ici)
                .accessibilityLabel(nom)
                .cadre(ici)
                .onTapGesture { ici = true }
        }
    }
}

/// Une somme, en euros.
struct ChampSomme: View {
    let nom: String
    @Binding var montant: Montant?
    @State private var texte = ""
    @FocusState private var ici: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(nom).texte(15, .semibold, .encreDouce).accessibilityHidden(true)
            HStack(spacing: 8) {
                TextField(nom, text: $texte, prompt: Text(verbatim: "")).font(.titre(20)).foregroundStyle(Color.encre)
                    .keyboardType(.decimalPad)
                    .focused($ici)
                    .accessibilityLabel(Textes.Bilan.enEuros(nom))
                Text(Textes.euros).font(.titre(18)).foregroundStyle(Color.gris).accessibilityHidden(true)
            }
            .cadre(ici)
            .onTapGesture { ici = true }
        }
        .onAppear { if let montant { texte = Self.ecrire(montant) } }
        // Ajouté ou effacé ailleurs : la case suit.
        .onChange(of: montant) { if Montant(lu: texte) != montant { texte = montant.map(Self.ecrire) ?? "" } }
        .onChange(of: texte) {
            let lu = Montant(lu: texte)
            if lu != montant { montant = lu }
        }
    }

    private static func ecrire(_ m: Montant) -> String { m.centimes.isMultiple(of: 100) ? Montant.milliers(m.centimes / 100) : String(m.complet.dropLast(2)) }
}

private extension View {
    func cadre(_ actif: Bool) -> some View {
        padding(.horizontal, 14)
            .frame(minHeight: 50)
            .background(Color.fond, in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(actif ? Color.violetFonce : .bordure, lineWidth: 1.5) }
            .contentShape(.rect)
    }
}

/// « Du », « Au », « À payer avant le » : la roue de l'iPhone, dans notre calendrier.
struct ChoixJour: View {
    let nom: String
    @Binding var jour: Jour
    /// Le premier jour possible.
    var depuis: Jour?

    var body: some View {
        DatePicker(selection: Binding { jour.date } set: { jour = Jour($0) ?? jour }, in: (depuis?.date ?? .distantPast)..., displayedComponents: .date) {
            Text(nom).texte(16, .medium, .encre)
        }
        .aLaFrancaise()
    }
}

struct ChoixMoment: View {
    let nom: String
    @Binding var moment: Moment
    let depuis: Jour

    var body: some View {
        DatePicker(selection: Binding { moment.date } set: { moment = Moment($0) ?? moment }, in: depuis.date...) {
            Text(nom).texte(16, .medium, .encre)
        }
        .aLaFrancaise()
    }
}

private extension View {
    func aLaFrancaise() -> some View {
        environment(\.locale, Locale(identifier: "fr_FR")).environment(\.calendar, .cabinet).environment(\.timeZone, Calendar.cabinet.timeZone).tint(Color.marine).frame(minHeight: 48)
    }
}

/// Moins, un nombre, plus.
struct MoinsPlus: View {
    let valeur: String
    let moins: String
    let plus: String
    let changer: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            bouton("minus", moins, -1)
            Text(valeur).texte(16, .semibold, .encre).monospacedDigit().frame(minWidth: 92).contentTransition(.numericText())
            bouton("plus", plus, 1)
        }
    }

    private func bouton(_ dessin: String, _ nom: String, _ pas: Int) -> some View {
        Button { changer(pas) } label: {
            Image(systemName: dessin).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.marine)
                .frame(width: 44, height: 44)
                .background(Color.bleuPale, in: .circle)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(nom)
    }
}

extension Calendar {
    /// Les jours du cabinet : à Paris, quel que soit le réglage de l'iPhone.
    static let cabinet: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        c.firstWeekday = 2
        return c
    }()
}

extension Jour {
    var date: Date { Calendar.cabinet.date(from: DateComponents(year: annee, month: mois, day: jour, hour: 12)) ?? .distantPast }

    init?(_ date: Date) {
        let c = Calendar.cabinet.dateComponents([.year, .month, .day], from: date)
        guard let a = c.year, let m = c.month, let j = c.day else { return nil }
        self.init(annee: a, mois: m, jour: j)
    }
}

extension Moment {
    var date: Date { Calendar.cabinet.date(from: DateComponents(year: jour.annee, month: jour.mois, day: jour.jour, hour: heure, minute: minute)) ?? .distantPast }

    init?(_ date: Date) {
        let c = Calendar.cabinet.dateComponents([.hour, .minute], from: date)
        guard let j = Jour(date), let h = c.hour, let m = c.minute else { return nil }
        self.init(jour: j, heure: h, minute: m)
    }
}
