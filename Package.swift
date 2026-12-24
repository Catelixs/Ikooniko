// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Ikooniko",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Ikooniko", path: "Sources/Ikooniko"),
        .testTarget(name: "IkoonikoTests", dependencies: ["Ikooniko"], path: "Tests/IkoonikoTests")
    ]
)
