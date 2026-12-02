// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SpeakType",
    platforms: [.macOS(.v14)],
    products: [.library(name: "SpeakTypeKit", targets: ["SpeakTypeKit"])],
    dependencies: [.package(path: "../common")],
    targets: [
        .target(name: "SpeakTypeCore"),
        .target(name: "SpeakTypeKit", dependencies: ["SpeakTypeCore", .product(name: "Common", package: "common")]),
        .executableTarget(name: "SpeakType", dependencies: ["SpeakTypeKit", .product(name: "Common", package: "common")]),
        .testTarget(name: "SpeakTypeCoreTests", dependencies: ["SpeakTypeCore"]),
    ]
)
