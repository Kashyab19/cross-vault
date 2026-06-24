// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "CryptoCore",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [
        .library(name: "CryptoCore", targets: ["CryptoCore"]),
    ],
    targets: [
        .target(name: "CryptoCore"),
        .testTarget(name: "CryptoCoreTests", dependencies: ["CryptoCore"]),
    ]
)
