// swift-tools-version: 6.0
// ReechoCore: platform-independent logic for Reecho (pipeline, session state, formatting).
// UI and system integration live in the app target, not here.

import PackageDescription

let package = Package(
    name: "ReechoCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ReechoCore", targets: ["ReechoCore"])
    ],
    targets: [
        .target(name: "ReechoCore"),
        .testTarget(name: "ReechoCoreTests", dependencies: ["ReechoCore"]),
    ]
)
