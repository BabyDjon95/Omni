// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Omni",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0")
    ],
    targets: [
        // transcribe.cpp — локальный рантайм распознавания речи (GGUF, Metal).
        .binaryTarget(
            name: "CTranscribe",
            url: "https://github.com/handy-computer/transcribe.cpp/releases/download/v0.6.0/TranscribeCpp.xcframework.zip",
            checksum: "f28118bb9223a5165319fff039af5ba0c8d645b55840ea9644c7d9ca88363ccd"
        ),
        .target(
            name: "TranscribeCpp",
            dependencies: ["CTranscribe"],
            path: "Vendor/TranscribeCpp/Sources/TranscribeCpp",
            linkerSettings: [
                .linkedLibrary("c++"),
                .linkedLibrary("z"),
                .linkedFramework("Accelerate"),
                .linkedFramework("Foundation"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit")
            ]
        ),
        .executableTarget(
            name: "Omni",
            dependencies: [
                .product(name: "Sparkle", package: "Sparkle"),
                "TranscribeCpp"
            ],
            path: "Sources/Omni"
        ),
        .executableTarget(
            name: "OmniWidget",
            path: "Sources/OmniWidget"
        ),
        .testTarget(
            name: "OmniTests",
            dependencies: ["Omni"],
            path: "Tests/OmniTests"
        )
    ]
)
