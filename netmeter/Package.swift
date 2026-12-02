// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NetMeter",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "NetMeterCore"),
        .executableTarget(name: "NetMeter", dependencies: ["NetMeterCore"]),
        .testTarget(name: "NetMeterCoreTests", dependencies: ["NetMeterCore"]),
    ]
)
