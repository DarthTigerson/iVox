// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "iVox",
    platforms: [.macOS(.v15)],
    products: [.library(name: "IVoxCore", targets: ["IVoxCore"])],
    targets: [
        .target(name: "IVoxCore"),
        .testTarget(name: "IVoxCoreTests", dependencies: ["IVoxCore"], resources: [.copy("Fixtures")]),
    ]
)
