// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "SuperMoverCore",
  platforms: [.macOS(.v14)],
  products: [
    .library(name: "SuperMoverCore", targets: ["SuperMoverCore"]),
  ],
  targets: [
    .target(name: "SuperMoverCore"),
    .testTarget(name: "SuperMoverCoreTests", dependencies: ["SuperMoverCore"]),
  ]
)
