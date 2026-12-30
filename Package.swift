// swift-tools-version: 5.10
import Foundation
import PackageDescription

let native = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .appendingPathComponent(".build/tiny").path
let package = Package(
  name: "Margin", platforms: [.macOS(.v14)],
  targets: [
    .systemLibrary(name: "CTinyASR"),
    .executableTarget(
      name: "Margin", dependencies: ["CTinyASR"],
      linkerSettings: [
        .unsafeFlags(["-L", native, "-Xlinker", "-dead_strip"])
      ]),
    .testTarget(name: "MarginTests", dependencies: ["Margin"]),
  ])
