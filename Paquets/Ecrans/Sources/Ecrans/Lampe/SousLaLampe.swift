import Noyau
import SwiftUI

/// Ce qui est posé sous la lampe du robot, et le panneau qui en parle.
struct SousLaLampe: View {
    let espace: Espace
    let lampe: Lampe

    var body: some View {
        switch lampe {
        case .prise: ScenePhoto(espace: espace)
        case .papier(let id):
            if let p = espace.papier(id) { ScenePapier(espace: espace, papier: p) }
        case .document(let id):
            if let d = espace.documents.documents.first(where: { $0.id == id }) {
                if d.fichier == true {
                    SceneOriginal(espace: espace, piece: .document(id), nom: d.nom, sous: d.sous)
                } else {
                    SceneDocument(espace: espace, document: d)
                }
            }
        case .original(let id):
            if let p = espace.papier(id) { SceneOriginal(espace: espace, piece: .papier(id), nom: Self.nom(p), sous: Textes.Envoi.description(p)) }
        case .courrier(let id):
            if let c = espace.messages.first(where: { $0.id == id })?.courrier { SceneCourrier(espace: espace, courrier: c) }
        case .fichier: SceneFichier(espace: espace)
        case .facture:
            if let f = espace.facturePrete { SceneFacture(espace: espace, facture: f) }
        case .signature(let id):
            if let d = espace.signature(id) { SceneSignature(espace: espace, document: d) }
        }
    }

    /// Le nom d'un papier une fois envoyé : « Froid Express 4 décembre 2026 ».
    static func nom(_ p: Papier) -> String { p.fournisseur + " " + p.jour.complet }
}

/// Le papier en haut, le panneau en bas. Quand le panneau est grand, il passe devant le papier.
struct Scene<Haut: View, Panneau: View>: View {
    @ViewBuilder let haut: Haut
    @ViewBuilder let panneau: Panneau

    var body: some View {
        ZStack(alignment: .bottom) {
            haut.padding(.top, 27).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            panneau
        }
    }
}

/// Le nom, le montant, et une phrase dessous.
struct TitreLu: View {
    let nom: String
    var montant: String?
    let sous: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            DeuxBouts {
                Text(Typo.afficher(nom)).font(.titre(20.5)).foregroundStyle(Color.encre)
            } droite: {
                if let montant { Text(montant).font(.titre(20.5)).foregroundStyle(Color.encre).monospacedDigit() }
            }
            if !sous.isEmpty { Text(Typo.afficher(sous)).texte(15, .regular, .encreDouce).contentTransition(.opacity) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Une ligne de détail : « Comptée en », « Marchandises ».
struct LigneDetail: View {
    let nom: String
    let valeur: String

    var body: some View {
        VStack(spacing: 0) {
            Trait()
            DeuxBouts {
                Text(nom).texte(15, .regular, .encreDouce)
            } droite: {
                Text(Typo.afficher(valeur)).texte(15, .semibold, .encre).multilineTextAlignment(.trailing)
            }
            .padding(.vertical, 9)
            .frame(minHeight: 42)
        }
        .accessibilityElement(children: .combine)
    }
}

extension Trajet {
    /// Où en sont ces papiers : le plus en retard donne le rythme. Le client voit « Reçue », puis « Rapprochée ».
    init(_ papiers: [Papier], aujourdhui: Jour) {
        let n = papiers.map(\.etape.rawValue).min() ?? 1, dernier = papiers.first { $0.etape.rawValue == n }
        let nature: Nature = papiers.contains { !$0.nature.estFeminin } ? .ticket : .facture, fini = n == Etape.rapprochee.rawValue
        let quand = { (s: Suivi?) -> String? in s.flatMap { $0.lieu ?? $0.quand.map { Textes.Envoi.quand($0, aujourdhui: aujourdhui) } } }
        let nom = { (e: Etape) in Textes.Envoi.etape(e, nature, plusieurs: papiers.count > 1) }
        let recu = Pas(id: 0, nom: nom(.recue), sous: quand(dernier?.suivi.first) ?? "")
        // Un document n'a pas de paiement en face : une fois reçu, il est arrivé.
        guard papiers.contains(where: { $0.nature != .document }) else {
            self.init(pas: [recu], faits: 1, avance: 0)
            return
        }
        self.init(pas: [
            recu,
            Pas(id: 1, nom: nom(.rapprochee), sous: fini ? quand(dernier?.suivi.last) ?? "" : dernier?.prevuLe.map(Textes.Envoi.prevu) ?? Textes.Envoi.enCours),
        ], faits: fini ? 2 : 1, avance: Double(n - 1) / Double(Etape.allCases.count - 1))
    }
}

// MARK: Un papier déjà là

private struct ScenePapier: View {
    let espace: Espace
    let papier: Papier

    var body: some View {
        Scene {
            if espace.exemple { PapierEclaire(feuillet: Feuillet(papier), lumiere: .lu) } else { Apercu(espace: espace, papier: papier) }
        } panneau: {
            PanneauBas {
                TitreLu(nom: papier.fournisseur, montant: papier.montant?.complet, sous: Textes.Envoi.description(papier))
                Trajet([papier], aujourdhui: espace.aujourdhui).padding(.top, 12).padding(.bottom, 14)
                if let c = papier.comptee { LigneDetail(nom: Textes.Envoi.comptee, valeur: c) }
                if let r = papier.reglement { LigneDetail(nom: papier.reglementNom ?? Textes.Envoi.payee, valeur: r) }
            } boutons: {
                if espace.exemple {
                    QuestionOuEnvoi(espace: espace, nom: papier.fournisseur, feuillet: Feuillet(papier))
                } else {
                    CoteACote {
                        Button(Textes.Envoi.uneQuestion) { espace.demander(sur: papier.fournisseur) }.buttonStyle(BoutonSecond())
                        Button(Textes.Papiers.voirOriginal) { espace.eclairer(.original(papier.id)) }.buttonStyle(BoutonPrincipal())
                    }
                }
            }
        }
    }
}

/// Le vrai papier, en petit. On le touche pour le lire en entier.
private struct Apercu: View {
    let espace: Espace
    let papier: Papier

    var body: some View {
        let original = espace.originaux[.papier(papier.id)]
        Button { espace.eclairer(.original(papier.id)) } label: {
            ZStack {
                Color.white
                if let fichier = original?.lisible {
                    PagesPDF(fichier: fichier).allowsHitTesting(false)
                } else if original == nil {
                    ProgressView().tint(Color.marine)
                } else {
                    Image(systemName: Icone.fichier.rawValue).font(.system(size: 34)).foregroundStyle(Color.chevron)
                }
            }
            .frame(width: 224, height: 276)
            .clipShape(.rect(cornerRadius: 3))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Textes.Papiers.voirOriginal)
        .padding(.vertical, 22)
        .task(id: papier.id) { await espace.ouvrir(original: .papier(papier.id)) }
    }
}

// MARK: Un document

private struct SceneDocument: View {
    let espace: Espace
    let document: DocumentClient

    var body: some View {
        Scene {
            if espace.exemple { PapierEclaire(feuillet: Feuillet(document), lumiere: .lu) }
        } panneau: {
            PanneauBas {
                TitreLu(nom: document.nom, sous: document.sous).padding(.bottom, 12)
                ForEach(document.lignes, id: \.self) { LigneDetail(nom: $0.nom, valeur: $0.valeur) }
                if !espace.exemple { Text(Textes.Papiers.sansOriginal(espace.collaborateur)).texte(14.5, .regular, .encreDouce).padding(.top, 10) }
            } boutons: {
                if espace.exemple {
                    QuestionOuEnvoi(espace: espace, nom: document.nom, feuillet: Feuillet(document))
                } else {
                    Button(Textes.Envoi.uneQuestion) { espace.demander(sur: document.nom) }.buttonStyle(BoutonPrincipal())
                }
            }
        }
    }
}

/// « Une question » à gauche, « Envoyer à quelqu'un » à droite : sous un papier dessiné, dans la société d'exemple.
private struct QuestionOuEnvoi: View {
    let espace: Espace
    let nom: String
    let feuillet: Feuillet

    var body: some View {
        CoteACote {
            Button(Textes.Envoi.uneQuestion) { espace.demander(sur: nom) }.buttonStyle(BoutonSecond())
            ShareLink(item: PapierAEnvoyer(feuillet), preview: SharePreview(nom)) { Text(Textes.Envoi.transmettre) }.buttonStyle(BoutonPrincipal())
        }
    }
}

/// Le vrai fichier, page après page. C'est lui qui part quand on l'envoie, jamais un dessin.
private struct SceneOriginal: View {
    let espace: Espace
    let piece: PieceRangee
    let nom: String
    let sous: String

    private var original: Original? { espace.originaux[piece] }

    var body: some View {
        VStack(spacing: 0) {
            TitreLu(nom: nom, sous: sous).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 12)
            page.frame(maxWidth: .infinity, maxHeight: .infinity)
            boutons.padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 10)
        }
        .background { Color.fond.ignoresSafeArea(edges: .bottom) }
        .clipShape(FormeFeuille())
        .task(id: piece) { await espace.ouvrir(original: piece) }
    }

    @ViewBuilder private var page: some View {
        if let fichier = original?.lisible {
            PagesPDF(fichier: fichier)
        } else if let phrase {
            Text(phrase).texte(16, .regular, .encreDouce).multilineTextAlignment(.center).padding(32)
        } else {
            ProgressView().tint(Color.marine)
        }
    }

    /// Pourquoi il ne se lit pas ici. Vide tant qu'il arrive.
    private var phrase: String? {
        switch original {
        case nil: nil
        case .la?: Textes.Papiers.pasLisible
        case .ratee?: Textes.Papiers.fermeSansReseau
        case .absent?: Textes.Papiers.sansOriginal(espace.collaborateur)
        }
    }

    private var boutons: some View {
        CoteACote {
            Button(Textes.Envoi.uneQuestion) { espace.demander(sur: nom) }.buttonStyle(BoutonSecond())
            if original == .ratee {
                Button(Textes.reessayer) { Task { await espace.ouvrir(original: piece) } }.buttonStyle(BoutonPrincipal())
            } else if original != .absent {
                Button(Textes.Envoi.transmettre) { Task { await espace.partager([(nom: nom, piece: piece)]) } }.buttonStyle(BoutonPrincipal())
                    .disabled(original == nil || espace.occupe)
            }
        }
    }
}

// MARK: Un courrier, et ce que j'en ai compris

private struct SceneCourrier: View {
    let espace: Espace
    let courrier: Courrier

    var body: some View {
        Scene {
            PapierEclaire(feuillet: Feuillet(courrier), lumiere: .lu)
        } panneau: {
            PanneauBas {
                ForEach(courrier.points, id: \.self) { p in
                    if p != courrier.points.first { Trait() }
                    HStack(spacing: 12) {
                        PointVert()
                        DeuxBouts {
                            NomEtSous(nom: p.titre, sous: p.detail)
                        } droite: {
                            if let m = p.montant { Text(m.rond).texte(16.5, .semibold, .encre).monospacedDigit() }
                        }
                    }
                    .padding(.vertical, 6)
                    .frame(minHeight: 52)
                    .accessibilityElement(children: .combine)
                }
            } boutons: {
                CoteACote {
                    Button(Textes.Envoi.uneQuestion) { espace.demander(sur: courrier.objet) }.buttonStyle(BoutonSecond())
                    Button(Textes.Papiers.clair) { espace.eteindre() }.buttonStyle(BoutonPrincipal())
                }
            }
        }
    }
}

// MARK: Un fichier entier

/// Toute une année dans un fichier : les factures se cochent une par une.
private struct SceneFichier: View {
    let espace: Espace

    var body: some View {
        Scene {
            // Son fichier part : rien n'est encore lu.
            if let l = espace.lecture { grille(l) } else { ProgressView().controlSize(.large).tint(.white).padding(.top, 60) }
        } panneau: {
            if let l = espace.lecture {
                PanneauBas {
                    Text(Textes.Bilan.lues(l.cochees)).font(.titre(20.5)).foregroundStyle(Color.encre).monospacedDigit()
                        .accessibilityAddTraits(.isHeader)
                    CoteACote(bord: .leading) {
                        legende(.vert, Textes.Bilan.manquaient(nouvelles(l), l.finie ? l.fichier.montant : nil))
                        legende(Color(0x9DB0D8), Textes.Bilan.etaientLa(l.cochees - nouvelles(l)))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
                    Trajet(pas: [
                        .init(id: 0, nom: Textes.Envoi.etapeFactures(.recue), sous: Textes.Envoi.quand(espace.horloge(), aujourdhui: espace.aujourdhui)),
                        .init(id: 1, nom: Textes.Envoi.etapeFactures(.rapprochee), sous: Textes.Envoi.enCours),
                    ], faits: 1, avance: l.finie ? 1.0 / 3 : 0)
                    .padding(.top, 10)
                } boutons: {
                    Button(Textes.continuer) { espace.terminerFichier() }.buttonStyle(BoutonPrincipal()).disabled(!l.finie)
                }
            }
        }
    }

    private func nouvelles(_ l: LectureFichier) -> Int { l.cochees - l.fichier.deja.count { $0 < l.cochees } }

    private func legende(_ couleur: Color, _ texte: String) -> some View {
        HStack(spacing: 7) {
            Circle().fill(couleur).frame(width: 8, height: 8)
            Text(texte).texte(14.5, .regular, .encreDouce).monospacedDigit()
        }
    }

    private func grille(_ l: LectureFichier) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(42), spacing: 8), count: 7), spacing: 8) {
            ForEach(0..<min(l.fichier.lues, 42), id: \.self) { i in
                PetiteFacture(deja: l.fichier.deja.contains(i), lue: i < l.cochees)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Textes.Bilan.lues(l.cochees))
    }
}

private struct PetiteFacture: View {
    let deja: Bool
    let lue: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4.5) {
            Capsule().frame(width: 17, height: 3).opacity(deja ? 0.7 : 1)
            Capsule().frame(width: 26, height: 2.4).opacity(0.45)
            Capsule().frame(width: 21, height: 2.4).opacity(0.45)
            Spacer(minLength: 0)
        }
        .foregroundStyle(deja ? Color(0xC9D6F2) : Color(0x7F91BC))
        .padding(8)
        .frame(width: 42, height: 51, alignment: .leading)
        .background(deja ? Color(0x5F77AE) : .white, in: .rect(cornerRadius: 5))
        .overlay(alignment: .bottomTrailing) {
            if lue, !deja {
                Image(systemName: Icone.coche.rawValue).font(.system(size: 8, weight: .black)).foregroundStyle(.white)
                    .frame(width: 17, height: 17).background(Color(0x0F8F82), in: .circle)
                    .offset(x: 3, y: 3)
                    .transition(.scale)
            }
        }
        .opacity(lue ? 1 : 0.35)
    }
}
