// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JaEnKey",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.1"),
    ],
    targets: [
        .target(name: "JaEnKeyCore"),
        .executableTarget(
            name: "JaEnKey",
            dependencies: ["JaEnKeyCore", .product(name: "Sparkle", package: "Sparkle")]
        ),
        .testTarget(name: "JaEnKeyCoreTests", dependencies: ["JaEnKeyCore"]),
    ]
)
