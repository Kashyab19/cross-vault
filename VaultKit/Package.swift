// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "VaultKit",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [
        .library(name: "VaultKit", targets: ["VaultKit"]),
    ],
    dependencies: [
        .package(path: "../CryptoCore"),
    ],
    targets: [
        .target(name: "VaultKit", dependencies: ["CryptoCore"]),
        .testTarget(name: "VaultKitTests", dependencies: ["VaultKit"]),
    ]
)
