// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HabitCore",
    platforms: [
        .iOS(.v26),
        // macOS 15 so `swift test` runs on a Mac that has not moved to macOS 26 yet.
        .macOS(.v15),
        .watchOS(.v26),
    ],
    products: [
        .library(name: "HabitCore", targets: ["HabitCore"]),
    ],
    targets: [
        .target(name: "HabitCore"),
        .testTarget(name: "HabitCoreTests", dependencies: ["HabitCore"]),
    ]
)
