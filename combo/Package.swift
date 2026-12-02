// swift-tools-version:5.9
import PackageDescription

let apps = ["NotchPlay", "SpeakType", "ClipShelf", "StayUp", "GrabText", "HuePick", "NetMeter", "FineTune"]

let package = Package(
    name: "Combo",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../common")] + apps.map { .package(path: "../" + $0.lowercased()) },
    targets: [
        .target(name: "ComboCore"),
        .executableTarget(name: "Combo", dependencies: ["ComboCore", .product(name: "Common", package: "common")] + apps.map { .product(name: $0 + "Kit", package: $0.lowercased()) }),
        .testTarget(name: "ComboCoreTests", dependencies: ["ComboCore"]),
    ]
)
