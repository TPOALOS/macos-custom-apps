// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "StayUp",
    platforms: [.macOS(.v14)],
    products: [.library(name: "StayUpKit", targets: ["StayUpKit"])],
    dependencies: [.package(path: "../common")],
    targets: [
        .target(name: "StayUpCore"),
        .target(name: "StayUpKit", dependencies: ["StayUpCore", .product(name: "Common", package: "common")]),
        .executableTarget(name: "StayUp", dependencies: ["StayUpKit", .product(name: "Common", package: "common")]),
        .testTarget(name: "StayUpCoreTests", dependencies: ["StayUpCore"]),
    ]
)
