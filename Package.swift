// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BuddhaSutra",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "BuddhaSutra",
            path: "Sources/BuddhaSutra",
            resources: [.copy("Resources")]
        )
    ]
)
