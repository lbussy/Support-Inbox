// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "IntakePersistence",
    platforms: [.macOS(.v14)],
    products: [.library(name: "IntakePersistence", targets: ["IntakePersistence"])],
    targets: [
        .target(name: "IntakePersistence"),
        .testTarget(name: "IntakePersistenceTests", dependencies: ["IntakePersistence"])
    ]
)
