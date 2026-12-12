// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "AppFeatures",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "AppFeatures", targets: ["AppFeatures"]),
    ],
    dependencies: [
        .package(path: "../HabitCore"),
        .package(path: "../HabitStore"),
        .package(path: "../DesignSystem"),
        .package(path: "../HealthService"),
    ],
    targets: [
        .target(
            name: "AppFeatures",
            dependencies: [
                .product(name: "HabitCore", package: "HabitCore"),
                .product(name: "HabitStore", package: "HabitStore"),
                .product(name: "DesignSystem", package: "DesignSystem"),
                .product(name: "HealthService", package: "HealthService"),
            ]
        ),
    ]
)
