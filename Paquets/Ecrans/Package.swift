// swift-tools-version: 6.2
import PackageDescription

// Pendant une animation, SwiftUI dessine parfois une liste hors du fil principal. Swift 6 y vérifie le fil, et ferme l'application :
// on retire cette vérification, comme le prévoit SE-0423. Le compilateur, lui, vérifie toujours tout.
let ecran: [SwiftSetting] = [.treatAllWarnings(as: .error), .defaultIsolation(MainActor.self), .unsafeFlags(["-Xfrontend", "-disable-dynamic-actor-isolation"])]

let package = Package(
    name: "Ecrans",
    platforms: [.iOS(.v26)],
    products: [.library(name: "Ecrans", targets: ["Ecrans"])],
    dependencies: [.package(path: "../Noyau"), .package(path: "../Robot")],
    targets: [
        .target(
            name: "Ecrans",
            dependencies: ["Noyau", "Robot"],
            resources: [.copy("Polices")],
            swiftSettings: ecran
        ),
        .testTarget(
            name: "EcransTests",
            dependencies: ["Ecrans", .product(name: "Noyau", package: "Noyau"), .product(name: "Demonstration", package: "Noyau")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
    ]
)
