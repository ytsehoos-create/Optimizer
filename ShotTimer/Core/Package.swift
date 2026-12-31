// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ShotTimerCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "ShotTimerCore", targets: ["ShotTimerCore"])],
    targets: [
        .target(name: "ShotTimerCore"),
        .testTarget(name: "ShotTimerCoreTests", dependencies: ["ShotTimerCore"]),
    ]
)
