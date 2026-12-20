// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "NitsPlatform",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "NitsPlatform", targets: ["NitsPlatform"]),
    ],
    dependencies: [
        .package(path: "../NitsCore"),
    ],
    targets: [
        .target(name: "NitsPlatform", dependencies: ["NitsCore"]),
        .testTarget(name: "NitsPlatformTests", dependencies: ["NitsPlatform", "NitsCore"]),
    ]
)
