// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HealthService",
    platforms: [
        .iOS(.v26),
        .macOS(.v15),
    ],
    products: [
        .library(name: "HealthService", targets: ["HealthService"]),
    ],
    dependencies: [
        .package(path: "../HabitCore"),
    ],
    targets: [
        .target(
            name: "HealthService",
            dependencies: [.product(name: "HabitCore", package: "HabitCore")]
        ),
    ]
)
