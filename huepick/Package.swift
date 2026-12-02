// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "HuePick",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "HuePickCore"),
        .executableTarget(name: "HuePick", dependencies: ["HuePickCore"]),
        .testTarget(name: "HuePickCoreTests", dependencies: ["HuePickCore"]),
    ]
)
