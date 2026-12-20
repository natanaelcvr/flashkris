// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FlashkrisCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "FlashkrisCore",
            targets: ["FlashkrisCore"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/open-spaced-repetition/swift-fsrs", from: "6.0.0"),
    ],
    targets: [
        .target(
            name: "FlashkrisCore",
            dependencies: [
                .product(name: "FSRS", package: "swift-fsrs"),
            ]
        ),
        .testTarget(
            name: "FlashkrisCoreTests",
            dependencies: ["FlashkrisCore"]
        ),
    ]
)
