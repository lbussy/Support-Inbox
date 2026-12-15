// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "IntakeCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "IntakeCore", targets: ["IntakeCore"]),
        .library(name: "InboxSamples", targets: ["InboxSamples"])
    ],
    targets: [
        .target(name: "IntakeCore"),
        .target(name: "InboxSamples", dependencies: ["IntakeCore"]),
        .testTarget(name: "IntakeCoreTests", dependencies: ["IntakeCore", "InboxSamples"])
    ]
)
