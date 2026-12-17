// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DimSyncCore",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "DimSyncCore", targets: ["DimSyncCore"]),
    ],
    targets: [
        .target(name: "DimSyncCore"),
        .testTarget(name: "DimSyncCoreTests", dependencies: ["DimSyncCore"]),
    ],
    swiftLanguageModes: [.v6]
)
