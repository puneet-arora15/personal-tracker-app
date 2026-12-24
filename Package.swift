// swift-tools-version: 6.0
import PackageDescription

// Built with xtool (https://xtool.sh): `xtool dev` builds, signs and installs from Linux.
// All logic lives in Packages/TrackerCore (tested on Linux); these targets are only SwiftUI/ActivityKit/UserNotifications.
let package = Package(
    name: "Tracker",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "Tracker", targets: ["Tracker"]),
        .library(name: "TrackerWidget", targets: ["TrackerWidget"]),
    ],
    dependencies: [
        .package(path: "Packages/TrackerCore"),
    ],
    targets: [
        .target(name: "Tracker", dependencies: [.product(name: "TrackerCore", package: "TrackerCore")]),
        .target(name: "TrackerWidget", dependencies: [.product(name: "TrackerCore", package: "TrackerCore")]),
    ],
    swiftLanguageModes: [.v5]
)
