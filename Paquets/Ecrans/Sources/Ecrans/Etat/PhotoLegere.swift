import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Une photo venue d'une autre application. L'iPhone la garde souvent en très grand, dans un genre que tous les ordinateurs ne lisent pas,
/// avec l'endroit où elle a été prise. Le cabinet n'a besoin que de l'image, et elle part dix fois plus vite.
nonisolated enum PhotoLegere {
    /// Assez pour lire un ticket pris de loin.
    private static let cote = 3000

    /// Vide quand le fichier part tel quel : un PDF, un tableau, ou une photo déjà légère.
    @concurrent static func faire(_ fichier: Data) async -> Data? {
        guard let source = CGImageSourceCreateWithData(fichier as CFData, nil), let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }),
              type.conforms(to: .image) else { return nil }
        // Un document numérisé en plusieurs pages : on n'en jette aucune.
        if type == .tiff, CGImageSourceGetCount(source) > 1 { return nil }
        let dit = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let grand = max(dit[kCGImagePropertyPixelWidth] as? Int ?? 0, dit[kCGImagePropertyPixelHeight] as? Int ?? 0)
        if [.jpeg, .png].contains(type), grand <= cote, dit[kCGImagePropertyGPSDictionary] == nil { return nil }
        let reglages: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: min(cote, max(grand, 1)),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, reglages as CFDictionary) else { return nil }
        let sortie = NSMutableData()
        guard let ecrit = CGImageDestinationCreateWithData(sortie, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(ecrit, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        return CGImageDestinationFinalize(ecrit) ? sortie as Data : nil
    }
}
