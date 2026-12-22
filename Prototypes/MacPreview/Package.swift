// swift-tools-version: 6.0
import PackageDescription
import Foundation

// Model-capable builds point to a local developer-built static archive.
// A default build is deliberately offline and has no external package resolution.
private let engine = ProcessInfo.processInfo.environment["AGENTHUB_ENGINE"].flatMap { $0.isEmpty ? nil : $0 }
if let root = engine {
    let pin = try? String(contentsOfFile:root + "/pinned-revision",encoding:.utf8)
    precondition(root.hasPrefix("/") && pin?.trimmingCharacters(in:.whitespacesAndNewlines) == "5dc06f60e3f02e04ff3a571343f91a11529229d3",
                 "Use the absolute output directory from Scripts/build-engine.sh")
}
private let includes:[CXXSetting] = engine.map { [.define("AH_NATIVE"),.unsafeFlags(["-I",$0+"/include"])] } ?? []
private let libraries:[LinkerSetting] = engine.map {
    [.unsafeFlags(["-L",$0,"-lAgentHubCompute"]),.linkedFramework("Accelerate"),.linkedLibrary("c++")]
} ?? []

let package = Package(
    name: "AgentHubPreview",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "AgentHubPreview", targets: ["AgentHubPreview"]),
        .executable(name: "agenthub-preview", targets: ["PreviewCLI"])
    ],
    targets: [
        .target(name: "RequestCore"),
        .target(name: "DemoModel", dependencies: ["RequestCore"]),
        .target(name: "ChatLogin"),
        .target(name: "MobileUI", dependencies: ["RequestCore"]),
        .target(name:"CInference",cxxSettings:includes,linkerSettings:libraries),
        .target(name:"LocalCompute",dependencies:["CInference","DemoModel"]),
        .executableTarget(name: "AgentHubPreview", dependencies: ["DemoModel", "ChatLogin", "MobileUI", "LocalCompute", "RequestCore"]),
        .executableTarget(name: "PreviewCLI",dependencies: ["DemoModel"]),
        .testTarget(name:"LocalComputeTests",dependencies:["LocalCompute"]),
        .testTarget(name: "MobileTests",dependencies:["MobileUI","RequestCore"]),
        .testTarget(name: "ChatLoginTests", dependencies: ["ChatLogin"]),
        .testTarget(name: "DemoModelTests", dependencies: ["DemoModel"])
    ],
    swiftLanguageModes: [.v6],
    cxxLanguageStandard:.cxx17
)
