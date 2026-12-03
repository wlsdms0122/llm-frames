// swift-tools-version: 6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "OCR",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "recognize", targets: ["OCRTool"])
    ],
    dependencies: [
        .package(path: "../tool-support")
    ],
    targets: [
        .target(
            name: "OCR",
            dependencies: [
                .product(name: "ToolSupport", package: "tool-support")
            ]
        ),
        .executableTarget(
            name: "OCRTool",
            dependencies: ["OCR"]
        ),
        .testTarget(
            name: "OCRTests",
            dependencies: [
                "OCR",
                .product(name: "ToolSupport", package: "tool-support")
            ]
        )
    ]
)
