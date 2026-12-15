// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "IntakeCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "IntakeCore", targets: ["IntakeCore"]),
        .library(name: "InboxSamples", targets: ["InboxSamples"])
    ],
    dependencies: [.package(path: "../IntakePersistence")],
    targets: [
        .target(name: "IntakeCore"),
        .target(name: "InboxSamples", dependencies: ["IntakeCore", "IntakePersistence"]),
        .testTarget(name: "IntakeCoreTests", dependencies: ["IntakeCore", "InboxSamples", "IntakePersistence"])
    ]
)
