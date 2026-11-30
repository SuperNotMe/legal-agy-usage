// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AgyUsage",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "AgyUsage"),
        .testTarget(
            name: "AgyUsageTests",
            dependencies: ["AgyUsage"],
            // 只装 Command Line Tools 时，SwiftPM 找不到 swift-testing 的宏插件，需要手动指定。
            swiftSettings: [.unsafeFlags(["-plugin-path", "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"])]
        ),
    ]
)
