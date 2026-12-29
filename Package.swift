// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ChakaMacOS",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ChakaKit", targets: ["ChakaKit"]),
        .executable(name: "ChakaMacOS", targets: ["ChakaMacOS"]),
        .executable(name: "ChakaServiceHelper", targets: ["ChakaServiceHelper"]),
    ],
    targets: [
        .target(name: "ChakaKit"),
        .executableTarget(
            name: "ChakaMacOS",
            dependencies: ["ChakaKit"],
            resources: [.process("Resources")]
        ),
        .executableTarget(
            name: "ChakaServiceHelper"
        ),
        .testTarget(
            name: "ChakaKitTests",
            dependencies: ["ChakaKit"]
        ),
    ]
)
