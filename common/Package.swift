// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "common",
    platforms: [.macOS(.v14)],
    products: [.library(name: "Common", targets: ["Common"])],
    targets: [
        .target(name: "Common"),
        .testTarget(name: "CommonTests", dependencies: ["Common"]),
    ]
)
