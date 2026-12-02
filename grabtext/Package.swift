// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "GrabText",
    platforms: [.macOS(.v14)],
    products: [.library(name: "GrabTextKit", targets: ["GrabTextKit"])],
    dependencies: [.package(path: "../common")],
    targets: [
        .target(name: "GrabTextCore"),
        .target(name: "GrabTextKit", dependencies: ["GrabTextCore", .product(name: "Common", package: "common")]),
        .executableTarget(name: "GrabText", dependencies: ["GrabTextKit", .product(name: "Common", package: "common")]),
        .testTarget(name: "GrabTextCoreTests", dependencies: ["GrabTextCore"]),
    ]
)
