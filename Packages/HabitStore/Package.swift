// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HabitStore",
    platforms: [
        .iOS(.v26),
        // macOS so `swift test` runs on a Mac without a simulator.
        .macOS(.v15),
    ],
    products: [
        .library(name: "HabitStore", targets: ["HabitStore"]),
    ],
    dependencies: [
        .package(path: "../HabitCore"),
        .package(path: "../HealthService"),
    ],
    targets: [
        .target(
            name: "HabitStore",
            dependencies: [
                .product(name: "HabitCore", package: "HabitCore"),
                .product(name: "HealthService", package: "HealthService"),
            ]
        ),
        .testTarget(
            name: "HabitStoreTests",
            dependencies: [
                "HabitStore",
                .product(name: "HabitCore", package: "HabitCore"),
                .product(name: "HealthService", package: "HealthService"),
            ]
        ),
    ]
)
