import AVFoundation
import Synchronization
import Vision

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
    nonisolated func regarder(plusieurs: Bool, connus: [String]) -> AsyncStream<Guet> { guetteur.regarder(plusieurs: plusieurs, connus: connus) }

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
        var connus: [String] = []
        var dernier = 0.0
        var guet = Guet()
        /// Change avec ce qu'il photographie : ce qui se lisait pour l'ancien ne compte plus.
        var tour = 0
        var sortie: AsyncStream<Guet>.Continuation?
    }
    private let etat = Mutex(Etat())

    func regarder(plusieurs: Bool, connus: [String]) -> AsyncStream<Guet> {
        let (flux, sortie) = AsyncStream.makeStream(of: Guet.self, bufferingPolicy: .bufferingNewest(1))
        etat.withLock { e in
            e.sortie?.finish()
            e = Etat(plusieurs: plusieurs, connus: connus, dernier: e.dernier, tour: e.tour + 1, sortie: sortie)
        }
        return flux
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput tampon: CMSampleBuffer, from connection: AVCaptureConnection) {
        let seconde = tampon.presentationTimeStamp.seconds
        let pris = etat.withLock { e -> Etat? in
            guard abs(seconde - e.dernier) > 0.1 else { return nil }
            e.dernier = seconde
            return e
        }
        guard let pris, let sortie = pris.sortie, let image = tampon.imageBuffer else { return }
        let oeil = VNImageRequestHandler(cvPixelBuffer: image, orientation: .up)
        var guet = pris.guet
        guet.voir(oeil, a: seconde, plusieurs: pris.plusieurs)
        rendre(guet, pris.tour, sortie)
        guard guet.doitLire(a: seconde) else { return }
        // Lire prend un moment : les images suivantes passent sans attendre.
        guet.lire(oeil, a: seconde, connus: pris.connus)
        rendre(guet, pris.tour, sortie)
    }

    private func rendre(_ guet: Guet, _ tour: Int, _ sortie: AsyncStream<Guet>.Continuation) {
        etat.withLock { if $0.tour == tour { $0.guet = guet } }
        sortie.yield(guet)
    }
}
