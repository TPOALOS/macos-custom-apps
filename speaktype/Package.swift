// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SpeakType",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "SpeakTypeCore"),
        .executableTarget(name: "SpeakType", dependencies: ["SpeakTypeCore"]),
        .testTarget(name: "SpeakTypeCoreTests", dependencies: ["SpeakTypeCore"]),
    ]
)
