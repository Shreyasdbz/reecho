// swift-tools-version: 6.0
// ReechoParakeet: the Parakeet TDT v3 speech engine (Core ML, through FluidAudio).
// Kept out of ReechoCore so the core and its tests build without the model runtime.
// See docs/architecture/decisions/0004-parakeet-v3-through-fluidaudio.md.

import PackageDescription

let package = Package(
    name: "ReechoParakeet",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ReechoParakeet", targets: ["ReechoParakeet"]),
        .executable(name: "reecho-parakeet-eval", targets: ["reecho-parakeet-eval"]),
    ],
    dependencies: [
        .package(path: "../ReechoCore"),
        .package(path: "../ReechoEvals"),
        // Apache-2.0. Pinned to an exact version; only its local model loading and inference are used.
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.15.5"),
    ],
    targets: [
        .target(
            name: "ReechoParakeet",
            dependencies: ["ReechoCore", .product(name: "FluidAudio", package: "FluidAudio")]),
        .executableTarget(
            name: "reecho-parakeet-eval",
            dependencies: ["ReechoParakeet", "ReechoCore", "ReechoEvals"]),
        .testTarget(name: "ReechoParakeetTests", dependencies: ["ReechoParakeet", "ReechoCore", "ReechoEvals"]),
    ]
)
