// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ClipShelf",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ClipShelfCore"),
        .executableTarget(name: "ClipShelf", dependencies: ["ClipShelfCore"]),
        .testTarget(name: "ClipShelfCoreTests", dependencies: ["ClipShelfCore"]),
    ]
)
