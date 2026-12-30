// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MonitorControls",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "DDC", linkerSettings: [.linkedFramework("IOKit")]),
        .executableTarget(name: "MonitorControls", dependencies: ["DDC"], path: "Sources/App"),
        .testTarget(name: "DDCTests", dependencies: ["DDC", "MonitorControls"]),
    ]
)
