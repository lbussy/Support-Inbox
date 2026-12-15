// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DropboxIntegration",
    platforms: [.macOS(.v14)],
    products: [.library(name: "DropboxIntegration", targets: ["DropboxIntegration"])],
    dependencies: [.package(path: "../IntakePersistence"), .package(path: "../IntakeSecurity")],
    targets: [
        .target(name: "DropboxIntegration", dependencies: ["IntakePersistence", "IntakeSecurity"]),
        .testTarget(name: "DropboxIntegrationTests", dependencies: ["DropboxIntegration", "IntakePersistence", "IntakeSecurity"])
    ]
)
