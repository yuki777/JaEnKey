// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JaEnKey",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "JaEnKeyCore"),
        .executableTarget(name: "JaEnKey", dependencies: ["JaEnKeyCore"]),
        .testTarget(name: "JaEnKeyCoreTests", dependencies: ["JaEnKeyCore"]),
    ]
)
