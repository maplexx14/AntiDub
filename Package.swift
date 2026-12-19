// swift-tools-version: 5.7

import PackageDescription

let package = Package(
    name: "AntiDub",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "AntiDubCore", targets: ["AntiDubCore"]),
        .executable(name: "AntiDub", targets: ["AntiDub"])
    ],
    targets: [
        .target(name: "AntiDubCore"),
        .executableTarget(name: "AntiDub", dependencies: ["AntiDubCore"]),
        .testTarget(name: "AntiDubCoreTests", dependencies: ["AntiDubCore"])
    ]
)
