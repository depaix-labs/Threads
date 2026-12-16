// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "ThreadsTests",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "t_threads",
            targets: ["ThreadsTests"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/swift-lco/Primitives.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Errors.git", branch: "master"),
        .package(url: "https://github.com/swift-tooling/TestFlows.git", branch: "master"),
        .package(path: ".."),
    ],
    targets: [
        .executableTarget(
            name: "ThreadsTests",
            dependencies: [
                .product(name: "Threads", package: "Threads"),
                .product(name: "Primitives", package: "Primitives"),
                .product(name: "Errors", package: "Errors"),
                .product(name: "TestFlows", package: "TestFlows"),
            ]
        ),
    ]
)
