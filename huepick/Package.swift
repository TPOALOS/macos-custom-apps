// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "HuePick",
    platforms: [.macOS(.v14)],
    products: [.library(name: "HuePickKit", targets: ["HuePickKit"])],
    dependencies: [.package(path: "../common")],
    targets: [
        .target(name: "HuePickCore"),
        .target(name: "HuePickKit", dependencies: ["HuePickCore", .product(name: "Common", package: "common")]),
        .executableTarget(name: "HuePick", dependencies: ["HuePickKit", .product(name: "Common", package: "common")]),
        .testTarget(name: "HuePickCoreTests", dependencies: ["HuePickCore"]),
    ]
)
