// swift-tools-version: 6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Frames",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "frames", targets: ["FramesTool"])
    ],
    targets: [
        .target(
            name: "Frames",
            plugins: ["PackageVersion"]
        ),
        .executableTarget(name: "PackageVersionTool"),
        .plugin(
            name: "PackageVersion",
            capability: .buildTool(),
            dependencies: ["PackageVersionTool"]
        ),
        .target(
            name: "FramesAVFoundation",
            dependencies: ["Frames"]
        ),
        .target(
            name: "FramesCoreText",
            dependencies: ["Frames"]
        ),
        .target(
            name: "FramesQuartz",
            dependencies: ["Frames"]
        ),
        .target(
            name: "FramesCommand",
            dependencies: [
                "Frames",
                "FramesAVFoundation",
                "FramesQuartz",
                "FramesCoreText"
            ],
            resources: [
                .copy("Resources/packs")
            ]
        ),
        .executableTarget(
            name: "FramesTool",
            dependencies: ["FramesCommand"]
        ),
        .target(
            name: "FramesTestMedia",
            dependencies: ["Frames"],
            path: "Tests/FramesTestMedia"
        ),
        .testTarget(
            name: "FramesTests",
            dependencies: [
                "Frames",
                "FramesAVFoundation",
                "FramesCoreText",
                "FramesTestMedia"
            ],
            resources: [
                .copy("Service/Text/Resources")
            ]
        ),
        .testTarget(
            name: "FramesAVFoundationTests",
            dependencies: ["FramesAVFoundation", "FramesTestMedia"]
        ),
        .testTarget(
            name: "FramesCoreTextTests",
            dependencies: ["FramesCoreText"]
        ),
        .testTarget(
            name: "FramesQuartzTests",
            dependencies: ["FramesQuartz", "FramesAVFoundation", "FramesTestMedia"]
        ),
        .testTarget(
            name: "FramesCommandTests",
            dependencies: ["FramesCommand", "Frames", "FramesTestMedia"]
        ),
        .testTarget(
            name: "FramesRenderTests",
            dependencies: [
                "Frames",
                "FramesAVFoundation",
                "FramesQuartz",
                "FramesCoreText",
                "FramesTestMedia"
            ]
        )
    ]
)
