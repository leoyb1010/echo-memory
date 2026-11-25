// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "EchoCore",
    platforms: [
        .iOS(.v18),
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "EchoCore",
            targets: ["EchoCore"]
        ),
        .executable(
            name: "echo-redact-cli",
            targets: ["EchoRedactCLI"]
        )
    ],
    targets: [
        .target(
            name: "EchoCore"
        ),
        .executableTarget(
            name: "EchoRedactCLI",
            dependencies: ["EchoCore"]
        ),
        .testTarget(
            name: "EchoCoreTests",
            dependencies: ["EchoCore"]
        )
    ]
)
