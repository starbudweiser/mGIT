// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "mGIT",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "mGITCore", targets: ["mGITCore"]),
        .executable(name: "mGIT", targets: ["mGIT"]),
        .executable(name: "mgit-cli", targets: ["mgitCLI"])
    ],
    targets: [
        .target(
            name: "mGITCore",
            path: "Sources/mGITCore"
        ),
        .executableTarget(
            name: "mGIT",
            dependencies: ["mGITCore"],
            path: "Sources/mGIT"
        ),
        .executableTarget(
            name: "mgitCLI",
            dependencies: ["mGITCore"],
            path: "Sources/mgitCLI"
        ),
        .testTarget(
            name: "mGITTests",
            dependencies: ["mGITCore", "mGIT"],
            path: "Tests/mGITTests"
        )
    ]
)
