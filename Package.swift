// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GCloudMenuBar",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "GCloudMenuBar"),
        .testTarget(name: "GCloudMenuBarTests", dependencies: ["GCloudMenuBar"]),
    ]
)
