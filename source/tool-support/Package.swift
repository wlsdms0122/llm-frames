// swift-tools-version: 6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "ToolSupport",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "ToolSupport", targets: ["ToolSupport"])
    ],
    targets: [
        .target(name: "ToolSupport"),
        .testTarget(
            name: "ToolSupportTests",
            dependencies: ["ToolSupport"]
        )
    ]
)
