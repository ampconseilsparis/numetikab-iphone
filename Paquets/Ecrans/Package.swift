// swift-tools-version: 6.2
import PackageDescription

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
            swiftSettings: [.treatAllWarnings(as: .error), .defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "EcransTests",
            dependencies: ["Ecrans", .product(name: "Noyau", package: "Noyau"), .product(name: "Demonstration", package: "Noyau")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
    ]
)
