// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sentinel",
    platforms: [
        .iOS(.v16),
        .macOS(.v13),
    ],
    products: [
        .library(name: "Sentinel", targets: ["Sentinel"]),
    ],
    targets: [
        .target(
            name: "Sentinel",
            path: "Sources/Sentinel"
        ),
        .testTarget(
            name: "SentinelTests",
            dependencies: ["Sentinel"],
            path: "Tests/SentinelTests"
        ),
    ],
    swiftLanguageModes: [.v6]
)
