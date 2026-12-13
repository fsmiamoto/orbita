// swift-tools-version: 6.0
import PackageDescription

let frameworks = "/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
let package = Package(
  name: "orbita", platforms: [.macOS(.v15)],
  targets: [
    .executableTarget(name: "orbita"),
    // Propagate framework lookup to SwiftPM’s generated runner on CLT-only Macs.
    .binaryTarget(name: "CLTTesting", path: "CLT.xcframework"),
    .testTarget(
      name: "orbitaTests", dependencies: ["orbita", "CLTTesting"],
      swiftSettings: [.unsafeFlags(["-F", frameworks])],
      linkerSettings: [
        .unsafeFlags([
          "-F", frameworks, "-Xlinker", "-rpath", "-Xlinker", frameworks, "-Xlinker", "-rpath",
          "-Xlinker", frameworks + "/../usr/lib",
        ])
      ]),
  ])
