// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ClipShelf",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../common")],
    targets: [
        .target(name: "ClipShelfCore"),
        .executableTarget(name: "ClipShelf", dependencies: ["ClipShelfCore", .product(name: "Common", package: "common")]),
        .testTarget(name: "ClipShelfCoreTests", dependencies: ["ClipShelfCore"]),
    ]
)
