// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Sotto",
    platforms: [.macOS(.v14)],
    dependencies: [
        // Free on-device speech models, downloaded inside the app.
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.7"), // Parakeet, Apache-2.0
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", exact: "1.1.1"),       // Whisper, MIT
    ],
    targets: [
        .executableTarget(
            name: "Sotto",
            dependencies: [
                .product(name: "FluidAudio", package: "FluidAudio"),
                .product(name: "WhisperKit", package: "WhisperKit"),
            ],
            path: "Sources/Sotto",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "SottoTests",
            dependencies: ["Sotto"],
            path: "Tests/SottoTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
