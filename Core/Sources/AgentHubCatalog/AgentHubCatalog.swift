import Foundation
import AgentHubCore

/// Only the signed product's own packaged default is eligible for the reviewed entry point.
/// Editors can pass untrusted bytes to ToolRegistry.review(override:) separately.
public enum AgentHubCatalog {
    package static func defaultBytes() throws -> Data {
        guard let url = Bundle.module.url(forResource: "tools.v1", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try Data(contentsOf: url)
    }

    public static func bundled() throws -> ToolRegistry {
        try ToolRegistry(reviewed: defaultBytes())
    }
}
