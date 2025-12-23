// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "MCPToolbox",
    products: [
        .library(
            name: "MCPToolbox",
            targets: ["MCPToolbox"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", exact: "1.7.0"),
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
            dependencies: []
        )
    ]
)
