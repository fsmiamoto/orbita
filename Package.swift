// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "orbita", platforms: [.macOS(.v15)],
  targets: [
    .executableTarget(name: "orbita"),
    .testTarget(name: "orbitaTests", dependencies: ["orbita"]),
  ])
