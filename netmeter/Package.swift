// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NetMeter",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../common")],
    targets: [
        .target(name: "NetMeterCore"),
        .executableTarget(name: "NetMeter", dependencies: ["NetMeterCore", .product(name: "Common", package: "common")]),
        .testTarget(name: "NetMeterCoreTests", dependencies: ["NetMeterCore"]),
    ]
)
