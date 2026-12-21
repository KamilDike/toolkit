// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacTools",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "MacTools", targets: ["MacTools"]),
    ],
    targets: [
        .executableTarget(name: "MacTools", resources: [
            .copy("Resources/restart-audio.applescript"),
            .copy("Resources/MenuBarIcon.pdf"),
        ]),
        .testTarget(name: "MacToolsTests", dependencies: ["MacTools"]),
    ],
    swiftLanguageModes: [.v5]
)
