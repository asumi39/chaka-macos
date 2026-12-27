// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ChakaMacOS",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ChakaKit", targets: ["ChakaKit"]),
        .executable(name: "ChakaMacOS", targets: ["ChakaMacOS"]),
    ],
    targets: [
        .target(name: "ChakaKit"),
        .executableTarget(
            name: "ChakaMacOS",
            dependencies: ["ChakaKit"],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "ChakaKitTests",
            dependencies: ["ChakaKit"]
        ),
    ]
)
