// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "StayUp",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../common")],
    targets: [
        .target(name: "StayUpCore"),
        .executableTarget(name: "StayUp", dependencies: ["StayUpCore", .product(name: "Common", package: "common")]),
        .testTarget(name: "StayUpCoreTests", dependencies: ["StayUpCore"]),
    ]
)
