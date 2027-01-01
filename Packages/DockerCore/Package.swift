// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DockerCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "DockerCore", targets: ["DockerCore"])
    ],
    targets: [
        .target(name: "DockerCore"),
        .testTarget(name: "DockerCoreTests", dependencies: ["DockerCore"])
    ]
)
