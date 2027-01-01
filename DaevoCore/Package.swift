// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DaevoCore",
    platforms: [.tvOS(.v17), .macOS(.v14)],
    products: [.library(name: "DaevoCore", targets: ["DaevoCore"])],
    targets: [
        .target(name: "DaevoCore"),
        .testTarget(name: "DaevoCoreTests", dependencies: ["DaevoCore"]),
    ]
)
