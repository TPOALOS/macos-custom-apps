// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NotchPlay",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "NotchPlayCore"),
        .executableTarget(name: "NotchPlay", dependencies: ["NotchPlayCore"]),
        .testTarget(name: "NotchPlayCoreTests", dependencies: ["NotchPlayCore"]),
    ]
)
