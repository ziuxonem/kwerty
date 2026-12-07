// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Kwerty",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Kwerty", path: "Sources/Kwerty")
    ],
    swiftLanguageModes: [.v5]
)
