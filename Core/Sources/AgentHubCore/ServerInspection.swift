import Foundation
import ConfCore

/// Snapshot-local identity prevents a request for one parse from selecting the same
/// ordinal in a newer document. No secret values or user-controlled keys are Codable.
public struct MCPServer: Codable, Sendable, Equatable, Identifiable {
    public struct ID: Codable, Sendable, Hashable {
        public let file: UUID
        public let snapshot: UUID
        public let mapOffset: Int
        public let ordinal: Int
    }
    public enum Transport: String, Codable, Sendable { case stdio, remote, unknown }
    public struct Reference: Codable, Hashable, Sendable {
        public enum Field: String, Codable, Sendable { case name, command, argument, environmentName, environmentValue, endpoint }
        public let server: ID
        public let field: Field
        public let index: Int
    }
    public struct Variable: Codable, Equatable, Sendable {
        public let name: Reference
        public let value: Reference
    }
    public let id: ID
    public let name: Reference
    public let transport: Transport
    public let command: Reference?
    public let arguments: [Reference]
    public let environment: [Variable]
    public let endpoint: Reference?
    public let configured: ConfiguredState
}

extension ConfigDocument {
    public func serverSummaries(in map: [String], file: UUID, switchField: SwitchField?) throws(ConfigIssue) -> [MCPServer] {
        guard let parsed, (1...6).contains(map.count), map.allSatisfy({ !$0.isEmpty && $0.utf8.count <= 50 })
        else { throw ConfigIssue(.unsupported) }
        let path = map.map(PathSegment.key)
        guard let root = parsed.root.value(at: path) else { throw ConfigIssue(.missing) }
        guard case .table(let servers) = root, servers.pairs.count <= 512 else { throw ConfigIssue(.type) }
        let keyStart = parsed.headers.first(where: { $0.path.starts(with: path) })?.range.lowerBound
            ?? parsed.entries.first(where: { $0.path.starts(with: path) })?.keyRange.lowerBound
        guard let keyStart else { throw ConfigIssue(.unsupported) }
        var result: [MCPServer] = []
        for (index, pair) in servers.pairs.enumerated() {
            let address = path + [.key(pair.key)]
            let line = parsed.headers.first(where: { $0.path == address })?.line
                ?? parsed.entries.first(where: { $0.path.starts(with: address) })?.line ?? 1
            guard case .table(let values) = pair.value, !pair.key.isEmpty else { throw ConfigIssue(.type, line: line) }
            let id = MCPServer.ID(file: file, snapshot: snapshotID, mapOffset: keyStart, ordinal: index)
            func ref(_ field: MCPServer.Reference.Field, _ index: Int = 0) -> MCPServer.Reference {
                MCPServer.Reference(server: id, field: field, index: index)
            }

            let command = values["command"]
            let url = values["url"]
            for data in [command, url].compactMap({ $0 }) {
                guard case .text(let text) = data, !text.isEmpty else { throw ConfigIssue(.type, line: line) }
            }
            let transport: MCPServer.Transport
            switch (command, url) {
            case (.some, nil): transport = .stdio
            case (nil, .some): transport = .remote
            default: transport = .unknown
            }
            var arguments: [MCPServer.Reference] = []
            if let args = values["args"] {
                guard case .array(let list) = args, list.count <= 256 else { throw ConfigIssue(.type, line: line) }
                for (i, value) in list.enumerated() {
                    guard case .text = value else { throw ConfigIssue(.type, line: line) }
                    arguments.append(ref(.argument, i))
                }
            }
            var environment: [MCPServer.Variable] = []
            if let env = values["env"] {
                guard case .table(let variables) = env, variables.pairs.count <= 256 else { throw ConfigIssue(.type, line: line) }
                for (i, variable) in variables.pairs.enumerated() {
                    guard case .text = variable.value else { throw ConfigIssue(.type, line: line) }
                    environment.append(.init(name: ref(.environmentName, i), value: ref(.environmentValue, i)))
                }
            }
            var state = ConfiguredState.unspecified
            if let field = switchField, let value = values[field.rawValue] {
                guard case .boolean(let flag) = value else { throw ConfigIssue(.type, line: line) }
                state = flag == field.stored(true) ? .enabled : .disabled
            }
            result.append(MCPServer(id: id, name: ref(.name), transport: transport,
                                    command: command == nil ? nil : ref(.command), arguments: arguments,
                                    environment: environment, endpoint: url == nil ? nil : ref(.endpoint), configured: state))
        }
        return result
    }

    /// CLI-only selection by one-based source order. Names do not go into shell history.
    package func previewSwitch(in map: [String], ordinal: Int, field: SwitchField, enabled: Bool,
                               insertIfAbsent: Bool) throws(ConfigIssue) -> DiffSummary {
        guard let parsed, (1...512).contains(ordinal),
              case .table(let servers) = parsed.root.value(at: map.map(PathSegment.key)),
              servers.pairs.indices.contains(ordinal - 1) else { throw ConfigIssue(.missing) }
        let original = servers.pairs[ordinal - 1]
        return try planSwitch(in: map, server: original.key, field: field, enabled: enabled,
                              insertIfAbsent: insertIfAbsent).diff
    }
}
