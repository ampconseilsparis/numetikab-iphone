@testable import Ecrans
import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

/// Une photo prêtée par une autre application part légère, droite, et sans dire où elle a été prise.
struct PhotoLegereTests {
    private func photo(_ large: Int, _ haut: Int, _ type: UTType, _ dit: [CFString: Any] = [:]) throws -> Data {
        let toile = try #require(CGContext(
            data: nil, width: large, height: haut, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        toile.setFillColor(CGColor(red: 0.9, green: 0.4, blue: 0.2, alpha: 1))
        toile.fill(CGRect(x: 0, y: 0, width: large, height: haut / 2))
        let image = try #require(toile.makeImage()), sortie = NSMutableData()
        let ecrit = try #require(CGImageDestinationCreateWithData(sortie, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(ecrit, image, dit as CFDictionary)
        try #require(CGImageDestinationFinalize(ecrit))
        return sortie as Data
    }

    private func lire(_ d: Data) throws -> (type: String?, large: Int?, haut: Int?, lieu: Bool) {
        let source = try #require(CGImageSourceCreateWithData(d as CFData, nil))
        let dit = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        return (CGImageSourceGetType(source) as String?, dit[kCGImagePropertyPixelWidth] as? Int, dit[kCGImagePropertyPixelHeight] as? Int, dit[kCGImagePropertyGPSDictionary] != nil)
    }

    private let ici: [CFString: Any] = [kCGImagePropertyGPSDictionary: [
        kCGImagePropertyGPSLatitude: 48.9, kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitude: 2.3, kCGImagePropertyGPSLongitudeRef: "E",
    ]]

    /// Prise debout : l'iPhone l'enregistre couchée, avec un mot pour la redresser.
    @Test func uneGrandePhotoCouchee() async throws {
        let grande = try photo(4032, 3024, .tiff, [kCGImagePropertyOrientation: 6])
        let l = try lire(try #require(await PhotoLegere.faire(grande)))
        #expect(l.type == UTType.jpeg.identifier && l.large == 2250 && l.haut == 3000)
    }

    @Test func lEndroitNePartPas() async throws {
        let prise = try photo(1200, 900, .jpeg, ici)
        #expect(try lire(prise).lieu)
        let l = try lire(try #require(await PhotoLegere.faire(prise)))
        #expect(!l.lieu && l.large == 1200 && l.haut == 900)
    }

    /// Déjà légère, ou pas une photo : on n'y touche pas.
    @Test func ceQuiPartTelQuel() async throws {
        for d in [try photo(1200, 900, .jpeg), try photo(1200, 900, .png), Data("%PDF-1.7".utf8), Data("une ligne".utf8), Data()] {
            #expect(await PhotoLegere.faire(d) == nil)
        }
    }
}
