// swift-tools-version: 6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Tracking",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "track", targets: ["TrackingTool"])
    ],
    dependencies: [
        .package(path: "../tool-support")
    ],
    targets: [
        .target(
            name: "Tracking",
            dependencies: [
                .product(name: "ToolSupport", package: "tool-support")
            ]
        ),
        .executableTarget(
            name: "TrackingTool",
            dependencies: ["Tracking"]
        ),
        .testTarget(
            name: "TrackingTests",
            dependencies: [
                "Tracking",
                .product(name: "ToolSupport", package: "tool-support")
            ],
            resources: [
                .copy("PlanarTracker/Resources")
            ]
        )
    ]
)
