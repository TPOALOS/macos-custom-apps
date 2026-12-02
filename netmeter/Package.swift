// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NetMeter",
    platforms: [.macOS(.v14)],
    products: [.library(name: "NetMeterKit", targets: ["NetMeterKit"])],
    dependencies: [.package(path: "../common")],
    targets: [
        .target(name: "NetMeterCore"),
        .target(name: "NetMeterKit", dependencies: ["NetMeterCore", .product(name: "Common", package: "common")]),
        .executableTarget(name: "NetMeter", dependencies: ["NetMeterKit", .product(name: "Common", package: "common")]),
        .testTarget(name: "NetMeterCoreTests", dependencies: ["NetMeterCore"]),
    ]
)
