// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "PlateKit",
  // macOS only so `swift test` can run the platform-independent parts (the outbox) on a Mac;
  // everything UIKit is `#if os(iOS)`.
  platforms: [.iOS(.v18), .macOS(.v15)],
  products: [
    .library(name: "PlateKit", targets: ["PlateKit"]),
  ],
  targets: [
    .target(
      name: "PlateKit",
      path: "Sources/PlateKit",
      swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    .testTarget(
      name: "PlateKitTests",
      dependencies: ["PlateKit"],
      path: "Tests/PlateKitTests",
      swiftSettings: [.swiftLanguageMode(.v5)]
    ),
  ]
)
