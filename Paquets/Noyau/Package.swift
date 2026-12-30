// swift-tools-version: 6.2
import PackageDescription

let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
    name: "Noyau",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [.library(name: "Noyau", targets: ["Noyau"])],
    targets: [
        .target(name: "Noyau", swiftSettings: strict),
        .testTarget(name: "NoyauTests", dependencies: ["Noyau"], swiftSettings: strict),
    ]
)
