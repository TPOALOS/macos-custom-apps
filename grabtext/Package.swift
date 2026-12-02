// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "GrabText",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../common")],
    targets: [
        .target(name: "GrabTextCore"),
        .executableTarget(name: "GrabText", dependencies: ["GrabTextCore", .product(name: "Common", package: "common")]),
        .testTarget(name: "GrabTextCoreTests", dependencies: ["GrabTextCore"]),
    ]
)
