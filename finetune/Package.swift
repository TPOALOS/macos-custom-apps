// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "FineTune",
    platforms: [.macOS(.v14)],
    products: [.library(name: "FineTuneKit", targets: ["FineTuneKit"])],
    dependencies: [.package(path: "../common")],
    targets: [
        .target(name: "FineTuneCore"),
        .target(name: "FineTuneKit", dependencies: ["FineTuneCore", .product(name: "Common", package: "common")]),
        .executableTarget(name: "FineTune", dependencies: ["FineTuneKit", .product(name: "Common", package: "common")]),
        .testTarget(name: "FineTuneCoreTests", dependencies: ["FineTuneCore"]),
    ]
)
