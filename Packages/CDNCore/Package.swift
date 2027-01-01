// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CDNCore",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "CDNCore",
            targets: ["CDNCore"]
        ),
        .executable(
            name: "CDNCoreVerify",
            targets: ["CDNCoreVerify"]
        )
    ],
    targets: [
        .target(
            name: "CDNCore",
            path: "Sources/CDNCore"
        ),
        .executableTarget(
            name: "CDNCoreVerify",
            dependencies: ["CDNCore"],
            path: "Sources/CDNCoreVerify"
        ),
        .testTarget(
            name: "CDNCoreTests",
            dependencies: ["CDNCore"],
            path: "Tests/CDNCoreTests"
        )
    ]
)
