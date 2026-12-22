import Foundation
import ConfCore

public enum Scope: String, Codable, Sendable { case home, project }
public enum AccessLevel: String, Codable, Sendable { case presence, inspect, candidate }

public struct ToolDefinition: Codable, Hashable, Sendable, Identifiable {
    public struct Instruction: Codable, Hashable, Sendable {
        public let scope: Scope
        public let patterns: [String]
        public let evidence: [String]
        public fileprivate(set) var access: AccessLevel
        public let detail: String
    }
    public struct Server: Codable, Hashable, Sendable {
        public let scope: Scope
        public let path: String
        public let format: ConfigFormat
        public let serverPath: [String]?
        public let evidence: [String]
        public fileprivate(set) var access: AccessLevel
        public let detail: String
    }
    public struct Switching: Codable, Hashable, Sendable {
        public let method: String
        public let evidence: [String]
        public let detail: String
        public let field: String?
        public let off: Bool?
        public let homeFile: String?
        public let format: String?
        public let keyRule: String?
        public let restore: String?
    }
    public struct ConfigLocation: Codable, Hashable, Sendable {
        public let kind: String
        public let name: String?
        public let evidence: [String]
        public let detail: String
    }
    public let id: String
    public let displayName: String
    public let surfaces: [String]
    public let lastVerified: String
    public let sources: [String: String]
    public fileprivate(set) var instructions: [Instruction]
    public fileprivate(set) var servers: [Server]
    public let switching: Switching
    public let configLocation: ConfigLocation
    public let qualifier: String

    fileprivate func inspectionOnly() -> Self {
        var result = self
        for i in instructions.indices where instructions[i].access == .candidate {
            result.instructions[i].access = .inspect
        }
        for i in servers.indices where servers[i].access == .candidate { result.servers[i].access = .inspect }
        return result
    }
}

public struct RegistryProblem: Error, Equatable, Sendable, LocalizedError {
    public enum Layer: String, Sendable { case schema, semantic, stale }
    public let layer: Layer
    public let line: Int
    init(_ layer: Layer, line: Int = 1) {
        self.layer = layer
        self.line = max(1, line)
    }
    public var errorDescription: String? {
        switch layer {
        case .schema: "Line \(line). Check the registry fields, text and paths."
        case .semantic: "Line \(line). Check for conflicting tools, dates, references or permissions."
        case .stale: "The list changed after review. Compare it again."
        }
    }
}

/// A registry describes candidates only. No method performs I/O, follows a URL or starts a tool.
public struct ToolRegistry: Sendable {
    public struct Match: Sendable, Equatable {
        public let id: String
        public let access: AccessLevel
    }
    public struct Review: Sendable {
        public let added: [String]
        public let replaced: [String]
        public let proposed: [ToolDefinition]
        fileprivate let baseline: UUID
    }

    public let tools: [ToolDefinition]
    private let revision = UUID()

    package init(reviewed data: Data) throws(RegistryProblem) {
        tools = try RegistryValidation.parse(data)
    }

    private init(validated tools: [ToolDefinition]) { self.tools = tools }

    public func review(override data: Data) throws(RegistryProblem) -> Review {
        let received = try RegistryValidation.parse(data)
        var proposed = tools
        var added: [String] = []
        var replaced: [String] = []
        for item in received {
            let next = item.inspectionOnly()
            guard RegistryValidation.permitsInspection(next) else { throw RegistryProblem(.semantic) }
            if let index = proposed.firstIndex(where: { $0.id == next.id }) {
                let current = proposed[index]
                guard current.configLocation == next.configLocation, current.switching == next.switching else {
                    throw RegistryProblem(.semantic)
                }
                proposed[index] = next
                replaced.append(item.id)
            } else {
                guard next.configLocation.kind == "unconfirmed",
                      next.switching.method == "unknown" else { throw RegistryProblem(.semantic) }
                proposed.append(next)
                added.append(item.id)
            }
        }
        try RegistryValidation.checkCollisions(proposed)
        return Review(added: added, replaced: replaced, proposed: proposed, baseline: revision)
    }

    public func approving(_ review: Review) throws(RegistryProblem) -> Self {
        guard review.baseline == revision else { throw RegistryProblem(.stale) }
        return Self(validated: review.proposed)
    }

    public func matches(_ path: String, in scope: Scope) -> [Match] {
        guard RegistryPath.safeInput(path) else { return [] }
        return tools.compactMap { tool in
            var levels = tool.servers.filter { $0.scope == scope && $0.path == path }.map(\.access)
            levels += tool.instructions.filter {
                $0.scope == scope && $0.patterns.contains { RegistryPath.matches($0, path) }
            }.map(\.access)
            guard !levels.isEmpty else { return nil }
            let level: AccessLevel = levels.contains(.presence) ? .presence : levels.contains(.inspect) ? .inspect : .candidate
            return Match(id: tool.id, access: level)
        }
    }
}

/// Match a relative name a component at a time. A single wildcard cannot cross a directory.
enum RegistryPath {
    static func safeInput(_ path: String) -> Bool {
        guard !path.isEmpty, path.utf8.count <= 1024, !path.contains("\\"),
              !path.contains(":"), !path.contains("*"), !path.contains("?"),
              RegistryValidation.clean(path, limit: 1024) else { return false }
        return path.split(separator: "/", omittingEmptySubsequences: false).allSatisfy {
            !$0.isEmpty && $0 != "." && $0 != ".." && $0.utf8.count <= 255
        }
    }

    static func valid(_ pattern: String, wildcard: Bool = false) -> Bool {
        guard !pattern.isEmpty, pattern.utf8.count <= 240 else { return false }
        let parts = pattern.split(separator: "/", omittingEmptySubsequences: false)
        for (i, p) in parts.enumerated() {
            if wildcard && i == parts.count - 1 && (p == "*.md" || p == "*.mdc") { continue }
            if wildcard && i == parts.count - 2 && p == "**" && i > 0 { continue }
            guard !p.isEmpty, p != ".", p != "..", p.first != " ", p.last != " ", !p.contains("  "),
                  p.utf8.allSatisfy({ (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0)
                      || [32, 45, 46, 95].contains($0) }) else { return false }
        }
        return true
    }

    static func matches(_ pattern: String, _ path: String) -> Bool {
        if !pattern.contains("*") { return path == pattern }
        let p = pattern.split(separator: "/")
        let actual = path.split(separator: "/")
        guard let file = actual.last, let expected = p.last else { return false }
        let recursive = p.count >= 2 && p[p.count - 2] == "**"
        let prefix = p.dropLast(recursive ? 2 : 1)
        guard actual.count > prefix.count, recursive || actual.count == p.count,
              actual.starts(with: prefix) else { return false }
        if expected.hasPrefix("*.") { return file.hasSuffix(expected.dropFirst()) }
        return expected == file
    }
}
