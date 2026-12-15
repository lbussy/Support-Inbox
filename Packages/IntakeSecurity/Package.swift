// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "IntakeSecurity",
    platforms: [.macOS(.v14)],
    products: [.library(name: "IntakeSecurity", targets: ["IntakeSecurity"])],
    dependencies: [.package(path: "../IntakePersistence")],
    targets: [
        .target(name: "IntakeSecurity", dependencies: ["IntakePersistence"]),
        .testTarget(name: "IntakeSecurityTests", dependencies: ["IntakeSecurity", "IntakePersistence"])
    ]
)
