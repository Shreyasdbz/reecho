// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ReechoLlama",
    platforms: [.macOS(.v14)],
    products: [.library(name: "ReechoLlama", targets: ["ReechoLlama"])],
    dependencies: [.package(path: "../ReechoCore")],
    targets: [
        .target(name: "ReechoLlama", dependencies: ["llama", .product(name: "ReechoCore", package: "ReechoCore")]),
        .binaryTarget(
            name: "llama",
            url: "https://github.com/ggml-org/llama.cpp/releases/download/b9500/llama-b9500-xcframework.zip",
            checksum: "4a2442dabd0b0232e5a8d3b898fc71ebc20481b9ee17a85a4ae0e046aef0b0ab"),
    ]
)
