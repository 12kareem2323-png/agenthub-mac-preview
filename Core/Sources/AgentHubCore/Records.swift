import Foundation

/// An opaque link, never the underlying secret, path, label, command or rule body.
/// References are meaningful only to an owner that already holds the corresponding data.
public struct ContentReference: Hashable, Codable, Sendable {
    public let id: UUID
    public init() { id = UUID() }
}

public struct DiscoveredFile: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable { case instructions, serverConfig, enablement, presence }
    public let id: UUID
    public let grant: UUID
    public let relativeName: ContentReference
    public let kind: Kind
    public let scope: Scope
    public let consumers: [ContentReference]
    public let observedAt: Date
    public let fingerprint: ContentReference?
}

public struct RuleDocument: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let title, body: ContentReference
    public let source: UUID
    public let targets: [ContentReference]
    public let baseline: ContentReference
}

public struct MasterRules: Codable, Sendable, Equatable {
    public let canonical: RuleDocument
    public let overrides: [ContentReference: ContentReference]
    public let lastExports: [ContentReference: ContentReference]
}

public struct Profile: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let name: ContentReference
    public let enabledServers: [MCPServer.ID]
    public let activeExports: [UUID]
    public let authorisedGrants: [UUID]
}

/// Planning metadata. Decoding a plan is never approval, and no file layer exists in this package.
public struct ChangeSet: Codable, Sendable, Equatable, Identifiable {
    public enum Reason: String, Codable, Sendable { case switchState, updateArgument, updateRules, restore }
    public enum Operation: Codable, Sendable, Equatable {
        case create(file: UUID, after: ContentReference)
        case modify(file: UUID, before: ContentReference, after: ContentReference, diff: DiffSummary)
        case delete(file: UUID, before: ContentReference)
        var file: UUID {
            switch self {
            case .create(let id, _), .modify(let id, _, _, _), .delete(let id, _): id
            }
        }
        var valid: Bool {
            if case .modify(_, let before, let after, let diff) = self {
                return before != after && diff.valid
            }
            return true
        }
    }
    public let id: UUID
    public let version: Int
    public let reason: Reason
    public let operations: [Operation]

    public init(id: UUID = UUID(), reason: Reason, operations: [Operation]) throws(ConfigIssue) {
        guard (1...64).contains(operations.count), operations.allSatisfy(\.valid),
              Set(operations.map(\.file)).count == operations.count else { throw ConfigIssue(.unsupported) }
        self.id = id
        self.version = 1
        self.reason = reason
        self.operations = operations
    }

    enum CodingKeys: String, CodingKey { case id, version, reason, operations }
    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        guard try fields.decode(Int.self, forKey: .version) == 1 else { throw ConfigIssue(.unsupported) }
        try self.init(id: fields.decode(UUID.self, forKey: .id), reason: fields.decode(Reason.self, forKey: .reason),
                      operations: fields.decode([Operation].self, forKey: .operations))
    }
}

private extension DiffSummary {
    var valid: Bool {
        let limit = ConfigDocument.byteLimit
        return (1...limit + 1).contains(line) && (0...limit).contains(byteOffset)
            && (0...limit - byteOffset).contains(removedBytes)
            && (0...limit - byteOffset).contains(insertedBytes)
            && (removedBytes != 0 || insertedBytes != 0)
    }
}

public struct BackupEntry: Codable, Sendable, Equatable, Identifiable {
    public enum Disposition: Codable, Sendable, Equatable {
        case absent
        case preserved(location: ContentReference, fingerprint: ContentReference)
    }
    public let id: UUID
    public let changeSetID: UUID
    public let timestamp: Date
    public let file: UUID
    public let originalPath: ContentReference
    public let disposition: Disposition
    public let reason: ChangeSet.Reason
}
