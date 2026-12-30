// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Robot",
    platforms: [.iOS(.v26)],
    products: [.library(name: "Robot", targets: ["Robot"])],
    dependencies: [.package(path: "../Noyau")],
    targets: [
        .target(name: "Robot", dependencies: ["Noyau"], swiftSettings: [.treatAllWarnings(as: .error), .defaultIsolation(MainActor.self)]),
    ]
)
