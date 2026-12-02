// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SpeakType",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../common")],
    targets: [
        .target(name: "SpeakTypeCore"),
        .executableTarget(name: "SpeakType", dependencies: ["SpeakTypeCore", .product(name: "Common", package: "common")]),
        .testTarget(name: "SpeakTypeCoreTests", dependencies: ["SpeakTypeCore"]),
    ]
)
