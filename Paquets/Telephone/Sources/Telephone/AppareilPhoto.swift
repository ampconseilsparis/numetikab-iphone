import AVFoundation
import Ecrans
import Noyau
import Observation
import SwiftUI

/// Le vrai appareil photo : il voit le papier, le prend, le redresse et le lit.
@Observable
public final class AppareilPhoto: Appareil {
    @ObservationIgnored private let _$observationRegistrar = Annonceur()
    @ObservationIgnored fileprivate let chambre = Chambre()
    /// Les papiers dans le viseur, en ce moment.
    fileprivate var vus: [Quadrilatere] = []
    /// Ceux qui viennent d'être pris ou choisis, remis droits. Vide tant que l'on vise.
    private var pris: [Tirage] = []
    /// L'appareil a servi. Un tableau ou une archive, choisi dans Fichiers, n'a pas d'image à montrer.
    private var vise = false
    /// Il montre ce qu'il voit. Éteint, l'accueil garde sa table.
    fileprivate var allume = false
    /// Les photos d'une pile se lisent une par une : la suivante attend celle-ci.
    @ObservationIgnored private var derniere: Task<[Cliche], Never>?

    public init() {}

    public var seul: Bool { true }

    public func ouvrir() async -> Bool {
        pris = []
        vus = []
        vise = true
        guard await AVCaptureDevice.requestAccess(for: .video) else { return false }
        let ouverte = await chambre.ouvrir()
        withAnimation(.easeOut(duration: 0.3)) { allume = ouverte }
        return ouverte
    }

    public func fermer() {
        allume = false
        vus = []
        Task { await chambre.fermer() }
    }

    public func voir(_ sujet: Sujet) -> AsyncStream<Int> {
        let images = chambre.regarder(plusieurs: sujet.coteACote)
        let (flux, sortie) = AsyncStream.makeStream(of: Int.self)
        let tache = Task {
            var calme = 0, dit = -1
            for await papiers in images {
                let immobile = !papiers.isEmpty && papiers.count == vus.count && zip(papiers, vus).allSatisfy { $0.proche(de: $1) }
                calme = immobile ? calme + 1 : 0
                withAnimation(.linear(duration: 0.12)) { vus = papiers }
                // Trois images de suite au même endroit : c'est net.
                let nets = calme >= 3 ? papiers.count : 0
                if nets != dit {
                    dit = nets
                    sortie.yield(nets)
                }
            }
            sortie.finish()
        }
        sortie.onTermination = { _ in tache.cancel() }
        return flux
    }

    public func prendre(_ sujet: Sujet) async -> [Cliche] {
        guard let photo = try? await chambre.prendre() else { return [Cliche(lecture: Lecture(nature: .facture), refus: .illisible)] }
        // La dernière image reste sous la lampe pendant la lecture.
        await chambre.fermer()
        return garder(await Lecteur.tirer(photo, plusieurs: false, connus: sujet.connus), .photo)
    }

    public func enchainer(_ sujet: Sujet) async -> Instantane? {
        guard let photo = try? await chambre.prendre() else { return nil }
        let avant = derniere, plusieurs = sujet.coteACote, connus = sujet.connus
        let lecture = Task {
            _ = await avant?.value
            return await Lecteur.tirer(photo, plusieurs: plusieurs, connus: connus).map { Self.cliche($0, .photo) }
        }
        derniere = lecture
        return Instantane(apercu: Cliche(fichier: photo, lecture: Lecture(nature: .document)), lecture: lecture)
    }

    public func lire(_ fichiers: [Data], _ sujet: Sujet, origine: Papier.Origine) async -> [Cliche] {
        pris = []
        vise = false
        var lus: [Tire] = []
        for f in fichiers { lus.append(await Lecteur.lire(f, connus: sujet.connus)) }
        return garder(lus, origine)
    }

    public func echantillon(_ sujet: Sujet, origine: Papier.Origine) -> [Cliche]? { nil }

    private func garder(_ tires: [Tire], _ origine: Papier.Origine) -> [Cliche] {
        pris = tires.compactMap { t in UIImage(data: t.image).map { Tirage($0, mots: t.mots) } }
        return tires.map { Self.cliche($0, origine) }
    }

    private static func cliche(_ t: Tire, _ origine: Papier.Origine) -> Cliche {
        Cliche(fichier: t.fichier, lecture: t.lecture, lignes: t.lignes, origine: origine, pages: t.pages, refus: t.refus, mots: t.mots)
    }

    public func image(_ sujet: Sujet, _ lumiere: Lumiere, cadre: CGRect) -> AnyView {
        if !pris.isEmpty { return AnyView(TiragesVue(pris, nets: lumiere != .refus, cadre: cadre)) }
        return vise ? AnyView(Viseur(appareil: self, lumiere: lumiere)) : AnyView(Color.clear)
    }
}

// MARK: Ce qui se voit

/// Tout l'écran, jusque sous la barre d'état.
private struct Viseur: View {
    let appareil: AppareilPhoto
    let lumiere: Lumiere

    var body: some View {
        GeometryReader { g in
            ZStack {
                Apercu(chambre: appareil.chambre)
                ForEach(Array(appareil.vus.enumerated()), id: \.offset) { _, q in
                    CoinsSuivis(coins: q.coins.map { Self.placer($0, g.size) })
                        .stroke(lumiere == .vise ? Color(red: 1, green: 0.89, blue: 0.36) : Color(red: 0.49, green: 1, blue: 0.88), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                }
                // Le déclic se voit : quand il enchaîne, l'image ne s'arrête pas.
                Color.white.opacity(lumiere == .eclair ? 0.75 : 0)
            }
        }
        .opacity(appareil.allume ? 1 : 0)
    }

    /// L'aperçu remplit son cadre et déborde sur les côtés : trois de large pour quatre de haut.
    private static func placer(_ p: CGPoint, _ taille: CGSize) -> CGPoint {
        let echelle = max(taille.width / 3, taille.height / 4), large = 3 * echelle, haut = 4 * echelle
        return CGPoint(x: p.x * large - (large - taille.width) / 2, y: p.y * haut - (haut - taille.height) / 2)
    }
}

/// Les quatre angles du papier, tels qu'il est posé.
private nonisolated struct CoinsSuivis: Shape {
    var coins: [CGPoint]

    var animatableData: AnimatablePair<AnimatablePair<CGPoint.AnimatableData, CGPoint.AnimatableData>, AnimatablePair<CGPoint.AnimatableData, CGPoint.AnimatableData>> {
        get { AnimatablePair(AnimatablePair(coins[0].animatableData, coins[1].animatableData), AnimatablePair(coins[2].animatableData, coins[3].animatableData)) }
        set {
            coins[0].animatableData = newValue.first.first
            coins[1].animatableData = newValue.first.second
            coins[2].animatableData = newValue.second.first
            coins[3].animatableData = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        Path { p in
            for i in 0..<4 {
                let ici = coins[i]
                let vers = { (autre: CGPoint) in CGPoint(x: ici.x + (autre.x - ici.x) * 0.16, y: ici.y + (autre.y - ici.y) * 0.16) }
                p.move(to: vers(coins[(i + 3) % 4]))
                p.addLine(to: ici)
                p.addLine(to: vers(coins[(i + 1) % 4]))
            }
        }
    }
}

private struct Apercu: UIViewRepresentable {
    let chambre: Chambre

    final class Vue: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var apercu: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> Vue {
        let v = Vue()
        v.backgroundColor = .black
        chambre.montrer(dans: v.apercu)
        v.apercu?.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ v: Vue, context: Context) {
        if let lien = v.apercu?.connection, lien.isVideoRotationAngleSupported(90) { lien.videoRotationAngle = 90 }
    }
}
