// swift-tools-version: 5.9
// CronBar — a native macOS crontab manager.
// Zero third-party dependencies: pure Swift + SwiftUI + AppKit.
import PackageDescription

let package = Package(
    name: "CronBar",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "CronBar", targets: ["CronBar"])
    ],
    targets: [
        .executableTarget(
            name: "CronBar",
            path: "Sources/CronBar"
        ),
        .testTarget(
            name: "CronBarTests",
            dependencies: ["CronBar"],
            path: "Tests/CronBarTests"
        )
    ]
)
