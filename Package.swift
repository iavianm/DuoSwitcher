// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DuoSwitcher",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "DuoSwitcher"),
        .testTarget(name: "DuoSwitcherTests", dependencies: ["DuoSwitcher"])
    ]
)
