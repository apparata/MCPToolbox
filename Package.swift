// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "MCPToolbox",
    platforms: [
        .macOS(.v14), .iOS(.v17), .visionOS(.v2), .tvOS(.v17)
    ],
    products: [
        .library(
            name: "MCPToolbox",
            targets: ["MCPToolbox"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", exact: "1.7.0"),
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.75.0"),
    ],
    targets: [
        .executableTarget(
            name: "mcptool",
            dependencies: [
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .target(name: "MCPToolbox")
            ]
        ),
        .target(
            name: "MCPToolbox",
            dependencies: [
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
                .product(name: "NIOHTTP1", package: "swift-nio"),
            ]
        )
    ]
)
