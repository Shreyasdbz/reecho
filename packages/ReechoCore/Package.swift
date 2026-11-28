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
        // The English word list the vocabulary matcher uses (SCOWL, see Resources/english-words-LICENSE.txt).
        .target(
            name: "ReechoCore",
            resources: [.copy("Resources/english-words.txt"), .copy("Resources/english-words-LICENSE.txt")]),
        .testTarget(name: "ReechoCoreTests", dependencies: ["ReechoCore"]),
    ]
)
