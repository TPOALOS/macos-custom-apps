// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NotchPlay",
    platforms: [.macOS(.v14)],
    products: [.library(name: "NotchPlayKit", targets: ["NotchPlayKit"])],
    dependencies: [.package(path: "../common")],
    targets: [
        .target(name: "NotchPlayCore"),
        .target(name: "NotchPlayKit", dependencies: ["NotchPlayCore", .product(name: "Common", package: "common")]),
        .executableTarget(name: "NotchPlay", dependencies: ["NotchPlayKit", .product(name: "Common", package: "common")]),
        .testTarget(name: "NotchPlayCoreTests", dependencies: ["NotchPlayCore"]),
    ]
)
