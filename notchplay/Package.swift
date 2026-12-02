// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NotchPlay",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../common")],
    targets: [
        .target(name: "NotchPlayCore"),
        .executableTarget(name: "NotchPlay", dependencies: ["NotchPlayCore", .product(name: "Common", package: "common")]),
        .testTarget(name: "NotchPlayCoreTests", dependencies: ["NotchPlayCore"]),
    ]
)
