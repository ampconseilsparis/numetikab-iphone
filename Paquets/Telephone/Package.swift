// swift-tools-version: 6.2
import PackageDescription

// Pendant une animation, SwiftUI dessine parfois une liste hors du fil principal. Swift 6 y vérifie le fil, et ferme l'application :
// on retire cette vérification, comme le prévoit SE-0423. Le compilateur, lui, vérifie toujours tout.
let ecran: [SwiftSetting] = [.treatAllWarnings(as: .error), .defaultIsolation(MainActor.self), .unsafeFlags(["-Xfrontend", "-disable-dynamic-actor-isolation"])]

let package = Package(
    name: "Telephone",
    platforms: [.iOS(.v26)],
    products: [.library(name: "Telephone", targets: ["Telephone"])],
    dependencies: [.package(path: "../Noyau"), .package(path: "../Ecrans")],
    targets: [
        .target(name: "Telephone", dependencies: ["Noyau", .product(name: "Liaison", package: "Noyau"), "Ecrans"], swiftSettings: ecran),
    ]
)
