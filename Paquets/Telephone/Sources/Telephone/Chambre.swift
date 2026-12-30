import AVFoundation
import Synchronization
import Vision

/// Les quatre coins d'un papier, entre 0 et 1, depuis le haut à gauche de l'image.
nonisolated struct Quadrilatere: Equatable, Sendable {
    var hautGauche: CGPoint
    var hautDroite: CGPoint
    var basDroite: CGPoint
    var basGauche: CGPoint

    /// Vision compte depuis le bas.
    init(_ o: VNRectangleObservation) {
        let r = { (p: CGPoint) in CGPoint(x: p.x, y: 1 - p.y) }
        hautGauche = r(o.topLeft)
        hautDroite = r(o.topRight)
        basDroite = r(o.bottomRight)
        basGauche = r(o.bottomLeft)
    }

    var coins: [CGPoint] { [hautGauche, hautDroite, basDroite, basGauche] }

    /// La part de l'image qu'il occupe.
    var aire: CGFloat {
        let c = coins
        var double: CGFloat = 0
        for i in 0..<4 {
            let a = c[i], b = c[(i + 1) % 4]
            double += a.x * b.y - b.x * a.y
        }
        return abs(double) / 2
    }

    var centre: CGPoint { CGPoint(x: coins.map(\.x).reduce(0, +) / 4, y: coins.map(\.y).reduce(0, +) / 4) }

    /// Ce point est-il posé dessus ?
    func couvre(_ p: CGPoint) -> Bool {
        let c = coins
        let cotes = (0..<4).map { i in
            let a = c[i], b = c[(i + 1) % 4]
            return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
        }
        return cotes.allSatisfy { $0 >= 0 } || cotes.allSatisfy { $0 <= 0 }
    }

    /// Presque au même endroit : la main ne bouge plus.
    func proche(de autre: Quadrilatere) -> Bool {
        zip(coins, autre.coins).allSatisfy { hypot($0.x - $1.x, $0.y - $1.y) < 0.025 }
    }

    /// Les papiers d'une image, de haut en bas puis de gauche à droite.
    static func chercher(_ lecteur: VNImageRequestHandler, plusieurs: Bool) -> [Quadrilatere] {
        let entier = VNDetectDocumentSegmentationRequest(), autour = VNDetectRectanglesRequest()
        autour.maximumObservations = 6
        autour.minimumConfidence = 0.6
        autour.minimumAspectRatio = 0.2
        autour.minimumSize = 0.15
        try? lecteur.perform(plusieurs ? [entier, autour] : [entier])
        let papier = (entier.results ?? []).prefix(1).map(Quadrilatere.init).filter { $0.aire > 0.08 }
        guard plusieurs else { return papier }
        // Les papiers posés à côté comptent aussi. Un tableau dessiné sur la facture, non.
        let voisins = (autour.results ?? []).map(Quadrilatere.init).filter { v in papier.allSatisfy { !$0.couvre(v.centre) && !v.couvre($0.centre) } }
        return (papier + voisins).sorted { a, b in
            abs(a.hautGauche.y - b.hautGauche.y) > 0.15 ? a.hautGauche.y < b.hautGauche.y : a.hautGauche.x < b.hautGauche.x
        }
    }
}

/// L'appareil photo de l'iPhone. Il travaille sur sa propre file : l'écran ne l'attend jamais.
actor Chambre {
    private nonisolated let file = DispatchSerialQueue(label: "fr.numetikab.appareil")
    nonisolated var unownedExecutor: UnownedSerialExecutor { file.asUnownedSerialExecutor() }

    private nonisolated let seance = Seance()
    private var session: AVCaptureSession { seance.session }
    private let photo = AVCapturePhotoOutput()
    private nonisolated let guetteur = Guetteur()
    private var prete = false
    private var declic: Declic?

    nonisolated enum Panne: Error { case pasDePhoto }

    /// L'aperçu de l'écran se branche ici. Tout le reste passe par la file.
    nonisolated func montrer(dans apercu: AVCaptureVideoPreviewLayer?) { apercu?.session = seance.session }

    func ouvrir() -> Bool {
        if !prete { prete = preparer() }
        guard prete else { return false }
        if !session.isRunning { session.startRunning() }
        return true
    }

    func fermer() {
        if session.isRunning { session.stopRunning() }
    }

    private func preparer() -> Bool {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        guard let oeil = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let entree = try? AVCaptureDeviceInput(device: oeil), session.canAddInput(entree), session.canAddOutput(photo)
        else { return false }
        session.addInput(entree)
        session.addOutput(photo)

        let flux = AVCaptureVideoDataOutput()
        flux.alwaysDiscardsLateVideoFrames = true
        flux.setSampleBufferDelegate(guetteur, queue: guetteur.file)
        if session.canAddOutput(flux) { session.addOutput(flux) }
        // L'application se tient toujours droite.
        for lien in session.connections where lien.isVideoRotationAngleSupported(90) { lien.videoRotationAngle = 90 }

        // Un papier se photographie de près.
        if (try? oeil.lockForConfiguration()) != nil {
            if oeil.isAutoFocusRangeRestrictionSupported { oeil.autoFocusRangeRestriction = .near }
            if oeil.isFocusModeSupported(.continuousAutoFocus) { oeil.focusMode = .continuousAutoFocus }
            oeil.unlockForConfiguration()
        }
        return true
    }

    /// Les papiers dans le viseur, une dizaine de fois par seconde.
    nonisolated func regarder(plusieurs: Bool) -> AsyncStream<[Quadrilatere]> { guetteur.regarder(plusieurs: plusieurs) }

    func prendre() async throws -> Data {
        guard session.isRunning else { throw Panne.pasDePhoto }
        defer { declic = nil }
        return try await withCheckedThrowingContinuation { suite in
            let d = Declic(suite)
            declic = d
            photo.capturePhoto(with: AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg]), delegate: d)
        }
    }
}

/// L'écran la montre pendant que la file la règle : AVFoundation le permet, Swift ne peut pas le savoir.
private nonisolated struct Seance: @unchecked Sendable {
    let session = AVCaptureSession()
}

/// Attend une photo, et la rend une seule fois.
private nonisolated final class Declic: NSObject, AVCapturePhotoCaptureDelegate {
    private let suite: Mutex<CheckedContinuation<Data, any Error>?>
    init(_ suite: CheckedContinuation<Data, any Error>) { self.suite = Mutex(suite) }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        if let donnees = photo.fileDataRepresentation() { rendre(.success(donnees)) } else { rendre(.failure(error ?? Chambre.Panne.pasDePhoto)) }
    }

    /// La prise a pu s'arrêter avant qu'une photo n'existe.
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?) {
        rendre(.failure(error ?? Chambre.Panne.pasDePhoto))
    }

    private func rendre(_ r: Result<Data, any Error>) {
        suite.withLock { s in
            s?.resume(with: r)
            s = nil
        }
    }
}

/// Regarde passer les images et y cherche des papiers.
private nonisolated final class Guetteur: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, Sendable {
    let file = DispatchQueue(label: "fr.numetikab.regard", qos: .userInitiated)

    private nonisolated struct Etat {
        var plusieurs = false
        var dernier = 0.0
        var sortie: AsyncStream<[Quadrilatere]>.Continuation?
    }
    private let etat = Mutex(Etat())

    func regarder(plusieurs: Bool) -> AsyncStream<[Quadrilatere]> {
        let (flux, sortie) = AsyncStream.makeStream(of: [Quadrilatere].self, bufferingPolicy: .bufferingNewest(1))
        etat.withLock { e in
            e.sortie?.finish()
            e.sortie = sortie
            e.plusieurs = plusieurs
        }
        return flux
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput tampon: CMSampleBuffer, from connection: AVCaptureConnection) {
        let heure = tampon.presentationTimeStamp.seconds
        let (sortie, plusieurs) = etat.withLock { e -> (AsyncStream<[Quadrilatere]>.Continuation?, Bool) in
            guard abs(heure - e.dernier) > 0.1 else { return (nil, false) }
            e.dernier = heure
            return (e.sortie, e.plusieurs)
        }
        guard let sortie, let image = tampon.imageBuffer else { return }
        sortie.yield(Quadrilatere.chercher(VNImageRequestHandler(cvPixelBuffer: image, orientation: .up), plusieurs: plusieurs))
    }
}
