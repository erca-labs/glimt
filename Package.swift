// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Glimt",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "GlimtKit"),
        .executableTarget(name: "Glimt", dependencies: ["GlimtKit"]),
        .testTarget(name: "GlimtKitTests", dependencies: ["GlimtKit"]),
    ]
)
