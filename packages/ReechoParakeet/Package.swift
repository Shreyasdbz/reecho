// swift-tools-version: 6.0
// Local speech engines: Parakeet TDT v3 (Core ML, via FluidAudio) and Whisper large-v3-turbo.
// ReechoCore and its tests build independently of both runtimes. See ADRs 0004 and 0011.

import PackageDescription

let package = Package(
    name: "ReechoParakeet",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ReechoParakeet", targets: ["ReechoParakeet"]),
        .executable(name: "reecho-eval", targets: ["reecho-eval"]),
    ],
    dependencies: [
        .package(path: "../ReechoCore"),
        .package(path: "../ReechoEvals"),
        .package(path: "../ReechoLlama"),
        // Apache-2.0. Pinned to an exact version; only its local model loading and inference are used.
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.15.5"),
    ],
    targets: [
        // Official whisper.cpp b5907 Apple build. Model weights are installed separately.
        .binaryTarget(
            name: "whisper",
            url: "https://github.com/ggml-org/whisper.cpp/releases/download/b5907/whisper-b5907-xcframework.zip",
            checksum: "2482ad38f3c8f25a0521d284c9ad3e5838aaa812f57c936f32624b9b7b1bc36c"),
        .target(
            name: "ReechoParakeet",
            dependencies: ["ReechoCore", "whisper", .product(name: "FluidAudio", package: "FluidAudio")]),
        // Uses FluidAudio directly for the optional CTC rescoring arm, which the app does not ship (ADR 0007).
        .executableTarget(
            name: "reecho-eval",
            dependencies: [
                "ReechoParakeet", "ReechoCore", "ReechoEvals", "ReechoLlama",
                .product(name: "FluidAudio", package: "FluidAudio"),
            ]),
        .testTarget(name: "ReechoParakeetTests", dependencies: ["ReechoParakeet", "ReechoCore", "ReechoEvals"]),
    ]
)
