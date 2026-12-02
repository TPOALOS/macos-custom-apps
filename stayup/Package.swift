// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "StayUp",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "StayUpCore"),
        .executableTarget(name: "StayUp", dependencies: ["StayUpCore"]),
        .testTarget(name: "StayUpCoreTests", dependencies: ["StayUpCore"]),
    ]
)
