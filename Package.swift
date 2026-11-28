// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MoriKit",
    defaultLocalization: "en",
    platforms: [.iOS("17.0"), .macOS("14.0")],
    products: [
        .library(name: "MoriKit", targets: ["MoriKit"]),
        .library(name: "MoriKitUI", targets: ["MoriKitUI"]),
        .executable(name: "mori-landmarks", targets: ["mori-landmarks"]),
    ],
    targets: [
        .target(name: "MoriKit"),
        .target(
            name: "MoriKitUI",
            dependencies: ["MoriKit"],
            resources: [.process("Resources")]
        ),
        .executableTarget(name: "mori-landmarks", dependencies: ["MoriKit", "MoriKitUI"]),
        .testTarget(name: "MoriKitTests", dependencies: ["MoriKit", "MoriKitUI"]),
    ]
)
