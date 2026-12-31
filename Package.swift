// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "iVox",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "IVoxCore", targets: ["IVoxCore"]),
        .executable(name: "ivox-cli", targets: ["ivox-cli"]),
    ],
    targets: [
        .target(name: "IVoxCore"),
        .executableTarget(name: "ivox-cli", dependencies: ["IVoxCore"]),
        .testTarget(name: "IVoxCoreTests", dependencies: ["IVoxCore"], resources: [.copy("Fixtures")]),
    ]
)
