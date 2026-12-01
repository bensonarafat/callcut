// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Callcut",
    platforms: [
        .macOS(.v15),
        .iOS(.v18),
    ],
    products: [
        .library(name: "CallcutCore", targets: ["CallcutCore"]),
        .library(name: "CallcutTranscription", targets: ["CallcutTranscription"]),
        .library(name: "CallcutMediaEngine", targets: ["CallcutMediaEngine"]),
        .library(name: "CallcutAIDirector", targets: ["CallcutAIDirector"]),
        .library(name: "CallcutDesignSystem", targets: ["CallcutDesignSystem"]),
        .executable(name: "CallcutMac", targets: ["CallcutMac"]),
    ],
    targets: [
        // MARK: - Shared Core Packages (macOS + iOS)
        .target(
            name: "CallcutCore",
            path: "Packages/CallcutCore/Sources/CallcutCore"
        ),
        .target(
            name: "CallcutTranscription",
            dependencies: ["CallcutCore"],
            path: "Packages/CallcutTranscription/Sources/CallcutTranscription"
        ),
        .target(
            name: "CallcutMediaEngine",
            dependencies: ["CallcutCore"],
            path: "Packages/CallcutMediaEngine/Sources/CallcutMediaEngine"
        ),
        .target(
            name: "CallcutAIDirector",
            dependencies: ["CallcutCore"],
            path: "Packages/CallcutAIDirector/Sources/CallcutAIDirector"
        ),
        .target(
            name: "CallcutDesignSystem",
            dependencies: ["CallcutCore"],
            path: "Packages/CallcutDesignSystem/Sources/CallcutDesignSystem"
        ),

        // MARK: - macOS Studio App (Phase 1 & 2)
        .executableTarget(
            name: "CallcutMac",
            dependencies: [
                "CallcutCore",
                "CallcutTranscription",
                "CallcutMediaEngine",
                "CallcutAIDirector",
                "CallcutDesignSystem",
            ],
            path: "Apps/CallcutMac/Sources"
        ),

        // MARK: - Test Suites
        .testTarget(
            name: "CallcutCoreTests",
            dependencies: ["CallcutCore"],
            path: "Packages/CallcutCore/Tests/CallcutCoreTests"
        ),
        .testTarget(
            name: "CallcutTranscriptionTests",
            dependencies: ["CallcutTranscription", "CallcutCore"],
            path: "Packages/CallcutTranscription/Tests/CallcutTranscriptionTests"
        ),
        .testTarget(
            name: "CallcutAIDirectorTests",
            dependencies: ["CallcutAIDirector", "CallcutCore"],
            path: "Packages/CallcutAIDirector/Tests/CallcutAIDirectorTests"
        ),
        .testTarget(
            name: "CallcutMediaEngineTests",
            dependencies: ["CallcutMediaEngine", "CallcutCore"],
            path: "Packages/CallcutMediaEngine/Tests/CallcutMediaEngineTests"
        ),
    ]
)
