// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DymeCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "DymeCore", targets: ["DymeCore"]),
    ],
    targets: [
        .target(name: "DymeCore"),
        .executableTarget(name: "behavior-report", dependencies: ["DymeCore"]),
        .testTarget(name: "DymeCoreTests", dependencies: ["DymeCore"]),
    ]
)
