// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "HuePick",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../common")],
    targets: [
        .target(name: "HuePickCore"),
        .executableTarget(name: "HuePick", dependencies: ["HuePickCore", .product(name: "Common", package: "common")]),
        .testTarget(name: "HuePickCoreTests", dependencies: ["HuePickCore"]),
    ]
)
