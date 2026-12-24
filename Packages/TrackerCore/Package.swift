// swift-tools-version: 6.0
import PackageDescription

// Pure Swift (no UIKit/SwiftUI) so it builds and tests on Linux:  swift test
let package = Package(
    name: "TrackerCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "TrackerCore", targets: ["TrackerCore"])],
    targets: [
        .target(name: "TrackerCore"),
        .testTarget(name: "TrackerCoreTests", dependencies: ["TrackerCore"]),
    ],
    swiftLanguageModes: [.v5]
)
