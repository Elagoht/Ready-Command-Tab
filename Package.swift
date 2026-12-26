// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "CommandTab",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "CommandTabCore"),
        .testTarget(name: "CommandTabCoreTests", dependencies: ["CommandTabCore"]),
    ]
)
