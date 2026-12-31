import Combine
import Noyau
import PhotosUI
import Robot
import SwiftUI
import UniformTypeIdentifiers

/// Toute l'application : la porte, puis l'accueil. Ce qu'il lit se pose par-dessus, et les panneaux au-dessus de tout.
public struct Racine: View {
    @Bindable private var espace: Espace
    @Environment(\.scenePhase) private var phase
    @State private var clavier = false
    @State private var photos: [PhotosPickerItem] = []

    public init(_ espace: Espace) {
        self.espace = espace
        assert(Icone.inconnues.isEmpty, "\(Icone.inconnues)")
    }

    public var body: some View {
        ecran
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in tasser(true) }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in tasser(false) }
            // De la porte du cabinet à la société d'exemple, tout glisse comme d'un écran à l'autre.
            .animation(espace.mouvement(.glisse), value: ObjectIdentifier(espace))
            .task(id: ObjectIdentifier(espace)) { await espace.vivre() }
            .task(id: espace.etat) { await espace.reessayer() }
            .onChange(of: phase) { changerPhase() }
            // L'appareil photo s'allume et s'éteint avec l'écran, et une réponse du cabinet se lit en la voyant.
            .onChange(of: espace.regarde, initial: true) { espace.veiller() }
            .onChange(of: espace.decouvre, initial: true) { espace.voirReponses() }
            .photosPicker(isPresented: ouvert(.photos), selection: $photos, maxSelectionCount: 20, matching: .images)
            .onChange(of: photos) { recevoirPhotos() }
            .fileImporter(isPresented: ouvert(.fichiers), allowedContentTypes: [.pdf, .image, .spreadsheet, .commaSeparatedText, .zip], allowsMultipleSelection: true) { recevoirFichiers($0) } onCancellation: { renoncer() }
    }

    private var ecran: some View {
        let ouverte = espace.porte == .ouverte
        return ZStack(alignment: .topLeading) {
            if ouverte { dedans.transition(.opacity) } else { porte.transition(.opacity) }
            if phase == .background, ouverte, !espace.fige { Rideau() }
        }
        .environment(\.pose, espace.fige)
        .gesture(Doigt { p in espace.regarder(p) })
        .sensoryFeedback(.success, trigger: espace.reussites)
        .sensoryFeedback(.impact(weight: .medium), trigger: espace.declics)
        .sensoryFeedback(.error, trigger: espace.ratees)
        .preferredColorScheme(.light)
    }

    // MARK: La porte

    private var porte: some View {
        ZStack(alignment: .topLeading) {
            FondNuit()
            if faisceau { lumiere }
            VStack(spacing: 0) {
                Bande(espace: espace, tassee: clavier).zIndex(1)
                ScenePorte(espace: espace).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
    }

    // MARK: Une fois entré

    private var dedans: some View {
        ZStack(alignment: .bottom) {
            EcranAccueil(espace: espace, clavier: clavier).accessibilityHidden(espace.lampe != nil || espace.panneau != nil)
            if let lampe = espace.lampe {
                lecture(lampe).geometryGroup().transition(.offset(y: 40).combined(with: .opacity)).accessibilityHidden(espace.panneau != nil)
            }
            if let panneau = espace.panneau {
                Color(0x0A0C14).opacity(0.44).ignoresSafeArea()
                    .onTapGesture { espace.montrer(nil) }
                    .accessibilityHidden(true)
                    .transition(.opacity)
                contenu(panneau).id(panneau).transition(.move(edge: .bottom))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    /// Un papier, un courrier, la lettre à signer : le robot les éclaire, sur tout l'écran.
    private func lecture(_ lampe: Lampe) -> some View {
        ZStack(alignment: .topLeading) {
            FondNuit()
            if faisceau { lumiere }
            VStack(spacing: 0) {
                Bande(espace: espace, tassee: clavier).zIndex(1)
                SousLaLampe(espace: espace, lampe: lampe).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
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

    private var lumiere: some View { Faisceau().padding(.leading, 48).padding(.top, 128).transition(.opacity) }

    /// La lumière du robot : sur un papier, ou sur la carte de la personne.
    private var faisceau: Bool {
        if espace.porte == .confirmer { return true }
        guard espace.porte == .ouverte, let lampe = espace.lampe else { return false }
        switch lampe {
        case .signature, .original: return false
        // Un vrai fichier se lit au grand jour : la lumière est pour les papiers dessinés de l'exemple.
        case .document(let id): return espace.exemple && espace.documents.documents.first { $0.id == id }?.fichier != true
        case .papier, .courrier, .fichier: return true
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
        Binding { espace.selecteur == s } set: {
            guard !$0, espace.selecteur == s else { return }
            espace.selecteur = nil
            // Ses photos ne disent pas s'il a renoncé : elles arrivent aussitôt, ou pas du tout.
            if s == .photos {
                Task {
                    try? await Task.sleep(for: .milliseconds(600))
                    if photos.isEmpty { renoncer() }
                }
            }
        }
    }

    private func renoncer() {
        espace.selecteur = nil
        espace.renoncerChoix()
    }

    private func recevoirPhotos() {
        guard !photos.isEmpty else { return }
        let choisies = photos
        photos = []
        // Celles qui ne sont plus dans l'iPhone se téléchargent : il voit déjà que je m'en occupe.
        espace.lire(choisies.count)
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
