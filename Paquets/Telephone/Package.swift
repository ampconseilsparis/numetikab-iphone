// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Telephone",
    platforms: [.iOS(.v26)],
    products: [.library(name: "Telephone", targets: ["Telephone"])],
    dependencies: [.package(path: "../Noyau")],
    targets: [
        .target(name: "Telephone", dependencies: ["Noyau"], swiftSettings: [.treatAllWarnings(as: .error), .defaultIsolation(MainActor.self)]),
    ]
)
