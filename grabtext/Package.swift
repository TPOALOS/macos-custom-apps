// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "GrabText",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "GrabTextCore"),
        .executableTarget(name: "GrabText", dependencies: ["GrabTextCore"]),
        .testTarget(name: "GrabTextCoreTests", dependencies: ["GrabTextCore"]),
    ]
)
