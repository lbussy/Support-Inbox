// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "IntakeCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "IntakeCore", targets: ["IntakeCore"]),
        .library(name: "InboxSamples", targets: ["InboxSamples"])
    ],
    dependencies: [.package(path: "../IntakePersistence"), .package(path: "../IntakeSecurity")],
    targets: [
        .target(name: "IntakeCore", dependencies: ["IntakeSecurity"]),
        .target(name: "InboxSamples", dependencies: ["IntakeCore", "IntakePersistence"]),
        .testTarget(name: "IntakeCoreTests", dependencies: ["IntakeCore", "InboxSamples", "IntakePersistence"])
    ]
)
