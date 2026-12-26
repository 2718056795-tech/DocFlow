// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "DocFlow", platforms: [.macOS(.v14)], targets: [
    .target(name: "DocFlow", path: "Core"),
    .testTarget(name: "CoreTests", dependencies: ["DocFlow"], path: "Tests")
])
