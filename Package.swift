// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HomeLogCore",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
    ],
    products: [
        .library(name: "HomeLogCore", targets: ["HomeLogCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "6.29.0"),
    ],
    targets: [
        .target(
            name: "HomeLogCore",
            dependencies: [
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
        .testTarget(
            name: "HomeLogCoreTests",
            dependencies: ["HomeLogCore"]
        ),
    ]
)
