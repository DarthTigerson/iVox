// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "iVox",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "IVoxCore", targets: ["IVoxCore"]),
        .executable(name: "ivox-cli", targets: ["ivox-cli"]),
        .executable(name: "iVox", targets: ["iVox"]),
    ],
    targets: [
        .target(name: "IVoxCore"),
        .executableTarget(name: "ivox-cli", dependencies: ["IVoxCore"]),
        .executableTarget(name: "iVox", dependencies: ["IVoxCore"], path: "Sources/iVoxApp",
                         resources: [.copy("Resources/iPods"), .copy("Resources/Demo")]),
        .testTarget(name: "IVoxCoreTests", dependencies: ["IVoxCore"], resources: [.copy("Fixtures")]),
    ]
)
