// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AgentHubCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .executable(name: "agenthub-check", targets: ["AgentHubCheck"]),
        .library(name: "AgentHubCore", targets: ["AgentHubCore"]),
        .library(name: "AgentHubCatalog", targets: ["AgentHubCatalog"])
    ],
    targets: [
        .target(name: "ConfCore", path: "Vendor/ConfCore", exclude: ["LICENSE", "ORIGIN.md"]),
        .target(name: "AgentHubCore", dependencies: ["ConfCore"]),
        .target(name: "AgentHubCatalog", dependencies: ["AgentHubCore"], resources: [.copy("tools.v1.json")]),
        .executableTarget(name: "AgentHubCheck", dependencies: ["AgentHubCatalog", "AgentHubCore"]),
        .testTarget(name: "AgentHubCoreTests", dependencies: ["AgentHubCore", "AgentHubCatalog"])
    ]
)
