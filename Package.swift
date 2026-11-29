// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SmartAF",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "SmartAF", targets: ["SmartAF"])],
    targets: [
        // Platform-neutral logic (cards, spaced repetition, Firestore encoding, feeds). No UI.
        .target(name: "SmartAFCore"),
        .executableTarget(name: "SmartAF", dependencies: ["SmartAFCore"]),
        // News "Redaktion": runs on GitHub Actions (Linux) every 30 minutes, see docs/redaktion.md
        .executableTarget(name: "Redaktion", dependencies: ["SmartAFCore"]),
        .testTarget(name: "SmartAFCoreTests", dependencies: ["SmartAFCore"]),
    ]
)
