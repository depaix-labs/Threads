// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "Threads",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "Threads",
            targets: ["Threads"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/swift-lco/Primitives.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Errors.git", branch: "master"),
    ],
    targets: [
        // a focused task deck: the values, the deck as one validated whole,
        // the changes people make and what follows from them
        .target(
            name: "Threads",
            dependencies: [
                .product(name: "Primitives", package: "Primitives"),
                .product(name: "Errors", package: "Errors"),
            ]
        ),
    ]
)
