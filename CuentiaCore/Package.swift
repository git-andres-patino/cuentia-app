// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CuentiaCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CuentiaCore", targets: ["CuentiaCore"])
    ],
    targets: [
        .target(name: "CuentiaCore"),
        .testTarget(name: "CuentiaCoreTests", dependencies: ["CuentiaCore"])
    ]
)
