// swift-tools-version: 6.2
import PackageDescription

// Le second réglage est expliqué dans `Paquets/Ecrans/Package.swift`.
let strict: [SwiftSetting] = [.treatAllWarnings(as: .error), .unsafeFlags(["-Xfrontend", "-disable-dynamic-actor-isolation"])]

let package = Package(
    name: "Noyau",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "Noyau", targets: ["Noyau"]),
        .library(name: "Liaison", targets: ["Liaison"]),
        .library(name: "Demonstration", targets: ["Demonstration"]),
    ],
    targets: [
        .target(name: "Noyau", swiftSettings: strict),
        .target(name: "Liaison", dependencies: ["Noyau"], swiftSettings: strict),
        .target(name: "Demonstration", dependencies: ["Noyau"], swiftSettings: strict),
        .testTarget(name: "NoyauTests", dependencies: ["Noyau"], exclude: ["Visages.txt"], swiftSettings: strict),
        .testTarget(name: "LiaisonTests", dependencies: ["Liaison"], swiftSettings: strict),
        .testTarget(name: "DemonstrationTests", dependencies: ["Demonstration"], swiftSettings: strict),
    ]
)
