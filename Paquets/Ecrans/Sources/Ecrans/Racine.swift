import Combine
import Noyau
import PhotosUI
import Robot
import SwiftUI
import UniformTypeIdentifiers

/// Toute l'application : la nuit et le robot en haut, la feuille blanche en dessous.
public struct Racine: View {
    @Bindable private var espace: Espace
    @Environment(\.scenePhase) private var phase
    @State private var clavier = false
    @State private var photos: [PhotosPickerItem] = []

    public init(_ espace: Espace) {
        self.espace = espace
        Badge.peindre()
        assert(Icone.inconnues.isEmpty, "\(Icone.inconnues)")
    }

    public var body: some View {
        let ouverte = espace.porte == .ouverte
        ZStack(alignment: .topLeading) {
            FondNuit()
            if faisceau { Faisceau().padding(.leading, 48).padding(.top, 128).transition(.opacity) }
            VStack(spacing: 0) {
                Bande(espace: espace, tassee: clavier).zIndex(1)
                ZStack(alignment: .bottom) {
                    if ouverte, let lampe = espace.lampe {
                        SousLaLampe(espace: espace, lampe: lampe).geometryGroup().transition(.offset(y: 40).combined(with: .opacity))
                    }
                    if ouverte {
                        FeuilleBlanche(espace: espace)
                    } else {
                        ScenePorte(espace: espace)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            if phase == .background, ouverte, !espace.fige { Rideau() }
        }
        .environment(\.pose, espace.fige)
        .gesture(Doigt { p in espace.regarder(p) })
        .sensoryFeedback(.success, trigger: espace.reussites)
        .sensoryFeedback(.impact(weight: .medium), trigger: espace.declics)
        .sensoryFeedback(.error, trigger: espace.ratees)
        .preferredColorScheme(.light)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in tasser(true) }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in tasser(false) }
        // De la porte du cabinet à la société d'exemple, tout glisse comme d'un écran à l'autre.
        .animation(espace.mouvement(.glisse), value: ObjectIdentifier(espace))
        .task(id: ObjectIdentifier(espace)) { await espace.vivre() }
        .task(id: espace.etat) { await espace.reessayer() }
        .onChange(of: phase) { changerPhase() }
        .photosPicker(isPresented: ouvert(.photos), selection: $photos, maxSelectionCount: 20, matching: .images)
        .onChange(of: photos) { recevoirPhotos() }
        .fileImporter(isPresented: ouvert(.fichiers), allowedContentTypes: [.pdf, .image, .spreadsheet, .commaSeparatedText, .zip], allowsMultipleSelection: true) { recevoirFichiers($0) }
    }

    /// La lumière du robot : sur un papier, ou sur la carte de la personne.
    private var faisceau: Bool {
        if espace.porte == .confirmer { return true }
        guard espace.porte == .ouverte, let lampe = espace.lampe else { return false }
        switch lampe {
        case .signature, .original: return false
        // Un vrai fichier se lit au grand jour : la lumière est pour les papiers dessinés de l'exemple.
        case .document(let id): return espace.exemple && espace.documents.documents.first { $0.id == id }?.fichier != true
        case .prise: return espace.prise.etape != .coupe
        case .papier, .courrier, .fichier, .facture: return true
        }
    }

    private func tasser(_ oui: Bool) { withAnimation(espace.mouvement(.bref)) { clavier = oui } }

    private func changerPhase() {
        switch phase {
        case .background: espace.sortir()
        case .active: espace.rentrer()
        default: break
        }
    }

    // MARK: Ses photos, ses fichiers

    private func ouvert(_ s: Selecteur) -> Binding<Bool> {
        Binding { espace.selecteur == s } set: { if !$0, espace.selecteur == s { espace.selecteur = nil } }
    }

    private func recevoirPhotos() {
        guard !photos.isEmpty else { return }
        let choisies = photos
        photos = []
        Task {
            // Celle qui ne s'ouvre pas compte aussi : le client saura qu'elle est à reprendre.
            var lues: [Data] = []
            for p in choisies { lues.append((try? await p.loadTransferable(type: Data.self)) ?? Data()) }
            await espace.recevoirFichiers(lues, origine: .photo)
        }
    }

    private func recevoirFichiers(_ r: Result<[URL], any Error>) {
        guard case .success(let urls) = r else { return }
        let lus = urls.map { url -> Data in
            let permis = url.startAccessingSecurityScopedResource()
            defer { if permis { url.stopAccessingSecurityScopedResource() } }
            return (try? Data(contentsOf: url)) ?? Data()
        }
        Task { await espace.recevoirFichiers(lus, origine: .fichier) }
    }
}

// MARK: La feuille

/// Cinq rubriques au plus sur une feuille blanche. Quand la lampe s'allume, la feuille glisse et laisse voir le papier.
private struct FeuilleBlanche: View {
    @Bindable var espace: Espace

    var body: some View {
        let baissee = espace.lampe != nil
        ZStack(alignment: .bottom) {
            rubriques
                .ignoresSafeArea(.keyboard, edges: .bottom)
                .accessibilityHidden(espace.panneau != nil)
            if let panneau = espace.panneau {
                Rectangle().fill(Color.nuit.opacity(0.5)).ignoresSafeArea(edges: .bottom)
                    .onTapGesture { espace.montrer(nil) }
                    .accessibilityHidden(true)
                    .transition(.opacity)
                contenu(panneau).id(panneau).transition(.move(edge: .bottom))
            }
        }
        .clipShape(FormeFeuille())
        .offset(y: baissee ? 780 : 0)
        .allowsHitTesting(!baissee)
        .accessibilityHidden(baissee)
    }

    private var rubriques: some View {
        TabView(selection: $espace.onglet) {
            Tab(Textes.Factures.rubrique, systemImage: Icone.factures.rawValue, value: Onglet.factures) {
                Pile(espace: espace, onglet: .factures) { RubriqueFactures(espace: espace) } dessus: { page($0) }
            }
            .badge(espace.pastille)
            if espace.rubriques.contains(.argent) {
                Tab(Textes.Argent.rubrique, systemImage: Icone.argent.rawValue, value: Onglet.argent) {
                    Pile(espace: espace, onglet: .argent) { RubriqueArgent(espace: espace) } dessus: { page($0) }
                }
            }
            Tab(Textes.Papiers.rubrique, systemImage: Icone.documents.rawValue, value: Onglet.documents) {
                Pile(espace: espace, onglet: .documents) { RubriqueDocuments(espace: espace) } dessus: { page($0) }
            }
            if espace.rubriques.contains(.equipe) {
                Tab(Textes.Equipe.rubrique, systemImage: Icone.equipe.rawValue, value: Onglet.equipe) {
                    Pile(espace: espace, onglet: .equipe) { RubriqueEquipe(espace: espace) } dessus: { page($0) }
                }
            }
            Tab(espace.collaborateur.isEmpty ? Textes.Questions.rubrique : espace.collaborateur, systemImage: Icone.questions.rawValue, value: Onglet.questions) {
                Pile(espace: espace, onglet: .questions) { RubriqueQuestions(espace: espace) } dessus: { page($0) }
            }
            .badge(espace.nonLus)
        }
        .tint(Color.marine)
        .onChange(of: espace.onglet) { espace.mot = nil }
        .onChange(of: espace.decouvre, initial: true) { espace.voirReponses() }
    }

    @ViewBuilder private func page(_ p: Page) -> some View {
        switch p {
        case .fournisseur(let id): PageFournisseur(espace: espace, id: id)
        case .dejaLa: PageDejaLa(espace: espace)
        case .sansVous: PageSansVous(espace: espace)
        case .annee: PageAnnee(espace: espace)
        case .geste(let id): PageGeste(espace: espace, id: id)
        case .rayon(let id): PageRayon(espace: espace, id: id)
        case .etSi: PageEtSi(espace: espace)
        case .votreMois: PageVotreMois(espace: espace)
        case .facture: PageFacture(espace: espace)
        case .avances: PageAvances(espace: espace)
        case .salarie(let id): PageSalarie(espace: espace, id: id)
        case .bulletins: PageBulletins(espace: espace)
        case .embauche: PageEmbauche(espace: espace)
        case .lot(let id): PageLot(espace: espace, id: id)
        }
    }

    @ViewBuilder private func contenu(_ p: Panneau) -> some View {
        switch p {
        case .sansPapier(let paiement): PanneauSansPapier(espace: espace, paiement: paiement)
        case .autrement(let but): PanneauAutrement(espace: espace, but: but)
        case .rappel: PanneauRappel(espace: espace)
        case .espace: PanneauEspace(espace: espace)
        case .fermerAcces: PanneauFermer(espace: espace)
        }
    }
}

/// Les deux coins du haut, arrondis. Le bas déborde : la feuille touche toujours le bord de l'écran.
nonisolated struct FormeFeuille: Shape {
    func path(in r: CGRect) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)
            .path(in: CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height + 140))
    }
}

/// Ce qui se voit dans la liste des applications ouvertes : le robot, et rien des comptes.
private struct Rideau: View {
    var body: some View {
        ZStack {
            FondNuit()
            Tete(.yeux(), antenne: .verte).frame(width: 190)
        }
    }
}

/// Le nombre de papiers qui manquent, sur la rubrique.
private enum Badge {
    static func peindre() {
        let barre = UITabBarAppearance()
        for genre in [barre.stackedLayoutAppearance, barre.inlineLayoutAppearance, barre.compactInlineLayoutAppearance] {
            for etat in [genre.normal, genre.selected] {
                etat.badgeBackgroundColor = UIColor(Color.jaune)
                etat.badgeTextAttributes = [.foregroundColor: UIColor(Color.encre)]
            }
        }
        UITabBar.appearance().standardAppearance = barre
        UITabBar.appearance().scrollEdgeAppearance = barre
    }
}
