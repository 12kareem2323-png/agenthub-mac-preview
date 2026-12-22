import Foundation
import ConfCore

public enum ConfiguredState: String, Codable, Sendable { case enabled, disabled, unspecified }

/// Strict inspection of the v0.74.0 Gemini CLI enablement side file. Stored state is
/// separate from any session, policy, runtime health or effective permission.
public struct EnablementMap: Sendable, CustomReflectable, CustomStringConvertible {
    private let flags: [String: Bool]
    public var description: String { "EnablementMap(contents hidden)" }
    public var customMirror: Mirror { Mirror(self, children: [:]) }

    public init(_ data: Data) throws(ConfigIssue) {
        let document = try ConfigDocument(data, format: .json)
        guard let tree = document.parsed else { throw ConfigIssue(.unsupported) }
        var result = [String: Bool]()
        for row in tree.root.pairs {
            let line = tree.headers.first(where: { $0.path == [.key(row.key)] })?.line
                ?? tree.entry([.key(row.key)])?.line ?? 1
            guard let key = Self.key(row.key), key.utf8.elementsEqual(row.key.utf8), result[key] == nil,
                  case .table(let map) = row.value, map.pairs.count == 1,
                  case .boolean(let stored) = map["enabled"] else { throw ConfigIssue(.type, line: line) }
            result[key] = stored
        }
        flags = result
    }

    /// Conservative subset of stable IDs. Other schemes require a host-specific review.
    private static func key(_ raw: String) -> String? {
        guard raw.utf8.count <= 256 else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty, value.utf8.allSatisfy({
            (97...122).contains($0) || (48...57).contains($0) || [32, 95, 46, 45].contains($0)
        }) else { return nil }
        return value
    }

    public func storedState(for raw: String) throws(ConfigIssue) -> ConfiguredState {
        guard let key = Self.key(raw) else { throw ConfigIssue(.unsupported) }
        guard let value = flags[key] else { return .unspecified }
        return value ? .enabled : .disabled
    }

    public func uniqueIDs(_ names: [String]) throws(ConfigIssue) -> Bool {
        guard names.count <= 4096 else { throw ConfigIssue(.limit) }
        var keys = Set<String>()
        for name in names {
            guard let key = Self.key(name) else { throw ConfigIssue(.unsupported) }
            if !keys.insert(key).inserted { return false }
        }
        return true
    }
}
