// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "CommandTab",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "CommandTabCore"),
        .executableTarget(
            name: "CommandTab",
            dependencies: ["CommandTabCore"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "CommandTabCoreTests", dependencies: ["CommandTabCore"]),
    ]
)
