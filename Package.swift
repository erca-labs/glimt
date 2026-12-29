// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Glimt",
    platforms: [.macOS(.v14)],
    dependencies: [.package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.1")],
    targets: [
        .target(name: "GlimtKit"),
        // Sparkle is only in the app itself, and build.sh puts it in Contents/Frameworks.
        .executableTarget(name: "Glimt", dependencies: ["GlimtKit", .product(name: "Sparkle", package: "Sparkle")],
                          linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
        .testTarget(name: "GlimtKitTests", dependencies: ["GlimtKit"]),
    ]
)
