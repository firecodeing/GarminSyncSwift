// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "GarminSync",
    platforms: [
        .macOS(.v15),
        .iOS(.v18),
    ],
    products: [
        .library(
            name: "GarminCore",
            targets: ["GarminCore"]
        ),
        .library(
            name: "GarminProtobuf",
            targets: ["GarminProtobuf"]
        ),
        .library(
            name: "BLEKit",
            targets: ["BLEKit"]
        ),
        .library(
            name: "Persistence",
            targets: ["Persistence"]
        ),
        .library(
            name: "HealthKitExport",
            targets: ["HealthKitExport"]
        ),
    ],
    dependencies: [
        .package(
            url: "https://github.com/apple/swift-protobuf.git",
            from: "1.43.0"
        ),
        .package(
            url: "https://github.com/garmin/fit-swift-sdk.git",
            from: "21.223.0"
        ),
        .package(
            url: "https://github.com/pointfreeco/sqlite-data",
            from: "1.9.0"
        ),
    ],
    targets: [
        .target(
            name: "GarminCore",
            dependencies: [
                .product(name: "SwiftProtobuf", package: "swift-protobuf"),
                .product(name: "FITSwiftSDK", package: "fit-swift-sdk"),
            ]
        ),
        .target(
            name: "BLEKit",
            dependencies: [
                "GarminCore",
            ]
        ),
        .target(
            name: "GarminProtobuf",
            dependencies: [
                "GarminCore",
                .product(name: "SwiftProtobuf", package: "swift-protobuf"),
            ]
        ),
        .target(
            name: "Persistence",
            dependencies: [
                .product(name: "SQLiteData", package: "sqlite-data"),
            ]
        ),
        .target(
            name: "HealthKitExport",
            dependencies: ["GarminCore", "Persistence"]
        ),
        .testTarget(
            name: "GarminCoreTests",
            dependencies: ["GarminCore", "GarminProtobuf"],
            resources: [
                .copy("Fixtures"),
            ]
        ),
        .testTarget(
            name: "PersistenceTests",
            dependencies: [
                "Persistence",
                .product(name: "SQLiteData", package: "sqlite-data"),
            ]
        ),
        .testTarget(
            name: "HealthKitExportTests",
            dependencies: ["HealthKitExport", "Persistence"]
        ),
        .testTarget(
            name: "BLEKitTests",
            dependencies: ["BLEKit"]
        ),
    ]
)
