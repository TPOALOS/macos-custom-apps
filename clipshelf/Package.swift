// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ClipShelf",
    platforms: [.macOS(.v14)],
    products: [.library(name: "ClipShelfKit", targets: ["ClipShelfKit"])],
    dependencies: [.package(path: "../common")],
    targets: [
        .target(name: "ClipShelfCore"),
        .target(name: "ClipShelfKit", dependencies: ["ClipShelfCore", .product(name: "Common", package: "common")]),
        .executableTarget(name: "ClipShelf", dependencies: ["ClipShelfKit", .product(name: "Common", package: "common")]),
        .testTarget(name: "ClipShelfCoreTests", dependencies: ["ClipShelfCore"]),
    ]
)
