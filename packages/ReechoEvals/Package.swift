// swift-tools-version: 6.0
// ReechoEvals: metrics and (later) the runner that scores the pipeline against a versioned corpus.

import PackageDescription

let package = Package(
    name: "ReechoEvals",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ReechoEvals", targets: ["ReechoEvals"])
    ],
    dependencies: [
        .package(path: "../ReechoCore")
    ],
    targets: [
        .target(name: "ReechoEvals", dependencies: ["ReechoCore"]),
        .testTarget(name: "ReechoEvalsTests", dependencies: ["ReechoEvals"]),
    ]
)
