// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TrackerCore",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "TrackerCore", targets: ["TrackerCore"])
    ],
    targets: [
        .target(name: "TrackerCore"),
        .testTarget(name: "TrackerCoreTests", dependencies: ["TrackerCore"])
    ]
)
