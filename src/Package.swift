// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Spill",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "Spill", targets: ["Spill"]),
        .library(name: "SpillCore", targets: ["SpillCore"]),
    ],
    targets: [
        .target(name: "SpillCore", linkerSettings: [.linkedFramework("ApplicationServices"), .linkedFramework("AppKit")]),
        .executableTarget(name: "Spill", dependencies: ["SpillCore"], linkerSettings: [.linkedFramework("Carbon")]),
        .testTarget(name: "SpillCoreTests", dependencies: ["SpillCore"]),
    ],
    swiftLanguageModes: [.v5]
)
