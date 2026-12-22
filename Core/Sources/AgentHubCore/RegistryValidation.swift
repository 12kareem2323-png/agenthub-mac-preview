import Foundation
import ConfCore

enum RegistryValidation {
    // Move this cutoff with the checked-in registry and its Python contract.
    static let reviewDate = "2026-12-18"
    private struct Wire: Decodable {
        let version: String
        let schemaVersion: Int
        let mode: String
        let tools: [ToolDefinition]
    }

    static func parse(_ raw: Data) throws(RegistryProblem) -> [ToolDefinition] {
        let doc: ConfigDocument
        do { doc = try ConfigDocument(raw, format: .json) }
        catch { throw RegistryProblem(.schema, line: error.line) }
        guard let tree = doc.parsed,
              fields(tree.rootValue) == ["schemaVersion", "version", "mode", "tools"],
              case .integer(1) = tree.root["schemaVersion"],
              let value = try? JSONDecoder().decode(Wire.self, from: raw),
              value.schemaVersion == 1, value.mode == "review-only",
              matches(value.version, #"^[0-9]+\.[0-9]+\.[0-9]+(-[a-z0-9.]+)?$"#, 48),
              (1...64).contains(value.tools.count)
        else { throw RegistryProblem(.schema) }
        var seen = Set<String>()
        for (i, item) in value.tools.enumerated() {
            let path: ValuePath = [.key("tools"), .index(i)]
            let line = tree.headers.first(where: { $0.path == path })?.line ?? 1
            guard let node = tree.root.value(at: path), validShape(item, node) else {
                throw RegistryProblem(.schema, line: line)
            }
            guard seen.insert(item.id).inserted, semantics(item) else {
                throw RegistryProblem(.semantic, line: line)
            }
        }
        try checkCollisions(value.tools)
        return value.tools
    }

    private static func fields(_ node: Value?) -> Set<String> {
        guard case .table(let table) = node else { return [] }
        return Set(table.pairs.map(\.key))
    }

    private static func matches(_ text: String, _ pattern: String, _ limit: Int) -> Bool {
        guard !text.isEmpty, text.utf8.count <= limit, text.utf8.allSatisfy({ (33...126).contains($0) }) else { return false }
        return text.range(of: pattern, options: .regularExpression) == text.startIndex..<text.endIndex
    }

    private static func label(_ text: String) -> Bool { matches(text, "^[a-z][a-z0-9-]*$", 36) }
    private static func field(_ text: String) -> Bool { matches(text, "^[A-Za-z_][A-Za-z0-9_-]*$", 50) }
    private static func distinct<T: Hashable>(_ a: [T], _ range: ClosedRange<Int>) -> Bool {
        range.contains(a.count) && Set(a).count == a.count
    }
    private static func evidence(_ tags: [String]) -> Bool { distinct(tags, 1...12) && tags.allSatisfy(label) }

    static func clean(_ text: String, limit: Int = 500) -> Bool {
        guard !text.isEmpty, text.unicodeScalars.count <= limit,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        return !text.unicodeScalars.contains {
            switch $0.value {
            case 0...31, 127...159, 0x061C, 0x200B...0x200F, 0x2028...0x202E, 0x2060...0x206F, 0xFEFF: true
            default: false
            }
        }
    }

    private static func source(_ s: String) -> Bool {
        guard s.utf8.count <= 450, s.utf8.allSatisfy({ (33...126).contains($0) }),
              s.hasPrefix("https://"), !s.contains("@"), !s.contains("\\"),
              let parts = URLComponents(string: s), parts.scheme == "https",
              parts.user == nil, parts.password == nil, parts.port == nil,
              parts.path.hasPrefix("/"), let host = parts.host, host.contains("."),
              s.hasPrefix("https://" + host + "/"), parts.string == s else { return false }
        return host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy {
            !$0.hasPrefix("-") && !$0.hasSuffix("-") && matches(String($0), "^[A-Za-z0-9-]+$", 63)
        }
    }

    private static func validDate(_ text: String) -> Bool {
        guard matches(text, #"^[0-9]{4}-[0-9]{2}-[0-9]{2}$"#, 10) else { return false }
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, parts[0] >= 1, (1...12).contains(parts[1]) else { return false }
        let leap = parts[0] % 4 == 0 && (parts[0] % 100 != 0 || parts[0] % 400 == 0)
        let days = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        return (1...days[parts[1] - 1]).contains(parts[2])
    }

    private static func validShape(_ t: ToolDefinition, _ node: Value) -> Bool {
        guard fields(node) == ["id","displayName","surfaces","lastVerified","sources","instructions","servers",
                               "switching","configLocation","qualifier"],
              case .table(let record) = node, label(t.id), clean(t.displayName, limit: 64), clean(t.qualifier),
              validDate(t.lastVerified), distinct(t.surfaces, 1...10),
              t.surfaces.allSatisfy({ clean($0, limit: 90) }), (1...32).contains(t.sources.count),
              t.sources.allSatisfy({ label($0.key) && source($0.value) }),
              distinct(t.instructions, 0...30), distinct(t.servers, 0...24) else { return false }

        for (i, entry) in t.instructions.enumerated() {
            let path: ValuePath = [.key("instructions"), .index(i)]
            guard fields(record.value(at: path)) == ["scope","patterns","evidence","access","detail"],
                  evidence(entry.evidence), clean(entry.detail), distinct(entry.patterns, 1...16),
                  entry.patterns.allSatisfy({ RegistryPath.valid($0, wildcard: true) }) else { return false }
        }
        for (i, entry) in t.servers.enumerated() {
            let path: ValuePath = [.key("servers"), .index(i)]
            guard fields(record.value(at: path)) == ["scope","path","format","serverPath","evidence","access","detail"],
                  entry.format != .markdown, RegistryPath.valid(entry.path),
                  evidence(entry.evidence), clean(entry.detail) else { return false }
            if entry.access == .presence {
                guard entry.serverPath == nil else { return false }
            } else {
                guard let keys = entry.serverPath, distinct(keys, 1...6), keys.allSatisfy(field) else { return false }
            }
        }
        let toggle = t.switching
        var expected: Set<String> = ["method", "evidence", "detail"]
        guard evidence(toggle.evidence), clean(toggle.detail) else { return false }
        switch toggle.method {
        case "vendor-ui", "unknown", "sidecar-proposal": break
        case "boolean", "vendor-list":
            guard let key = toggle.field, field(key) else { return false }
            expected.insert("field")
            if toggle.method == "boolean" {
                guard toggle.off != nil else { return false }
                expected.insert("off")
            }
        case "native-file":
            guard let location = toggle.homeFile, RegistryPath.valid(location), toggle.field == "enabled",
                  toggle.off == false, toggle.format == "json", toggle.keyRule == "lowercase-trim",
                  toggle.restore == "remove-id" else { return false }
            expected.formUnion(["homeFile", "field", "off", "format", "keyRule", "restore"])
        default: return false
        }
        guard fields(record["switching"]) == expected else { return false }
        let config = t.configLocation
        expected = ["kind","evidence","detail"]
        guard evidence(config.evidence), clean(config.detail) else { return false }
        switch config.kind {
        case "environment":
            guard let name = config.name, matches(name, "^[A-Z][A-Z0-9_]*$", 48) else { return false }
            expected.insert("name")
        case "file-flag":
            guard let name = config.name, matches(name, "^--[a-z][a-z0-9-]*$", 48) else { return false }
            expected.insert("name")
        case "unconfirmed": break
        default: return false
        }
        return expected == fields(record["configLocation"])
    }

    private static func semantics(_ t: ToolDefinition) -> Bool {
        let refs = t.instructions.flatMap(\.evidence) + t.servers.flatMap(\.evidence)
            + t.switching.evidence + t.configLocation.evidence
        guard t.lastVerified <= reviewDate, Set(refs).isSubset(of: t.sources.keys) else { return false }
        let location: (String, String?) = switch t.id {
        case "codex": ("environment","CODEX_HOME")
        case "claude-code": ("environment","CLAUDE_CONFIG_DIR")
        case "gemini-cli": ("environment","GEMINI_CLI_HOME")
        case "devin-local": ("file-flag","--config")
        default: ("unconfirmed",nil)
        }
        guard (t.configLocation.kind, t.configLocation.name) == location else { return false }
        let rule = t.switching
        switch t.id {
        case "codex": return rule.method == "boolean" && rule.field == "enabled" && rule.off == false
        case "gemini-cli":
            return rule.method == "native-file" && rule.homeFile == ".gemini/mcp-server-enablement.json"
        case "antigravity", "devin-local":
            return rule.method == "boolean" && rule.field == "disabled" && rule.off == true
        default: return !["boolean", "native-file"].contains(rule.method)
        }
    }

    static func checkCollisions(_ tools: [ToolDefinition]) throws(RegistryProblem) {
        guard tools.count <= 64 else { throw RegistryProblem(.semantic) }
        var opaque: [(Scope, String)] = [(.home, ".claude.json"), (.home, ".cursor/rules")]
        for tool in tools {
            for rule in tool.servers where rule.access == .presence { opaque.append((rule.scope, rule.path.lowercased())) }
            for rule in tool.instructions where rule.access == .presence {
                for pattern in rule.patterns { opaque.append((rule.scope, pattern.lowercased())) }
            }
        }
        for tool in tools {
            let paths = tool.servers.filter { $0.access != .presence }.map { ($0.scope, $0.path) }
                + tool.instructions.filter { $0.access != .presence }.flatMap { rule in rule.patterns.map { (rule.scope, $0) } }
            for (scope, hint) in paths {
                let path = hint.lowercased()
                guard !opaque.contains(where: { boundary, protected in
                    boundary == scope && (path == protected || path.hasPrefix(protected + "/")
                        || RegistryPath.matches(protected, path) || RegistryPath.matches(path, protected))
                }) else { throw RegistryProblem(.semantic) }
            }
        }
    }

    static func permitsInspection(_ tool: ToolDefinition) -> Bool {
        // Inspection requests are still just path descriptions. Keep user-added patterns
        // to document formats, and prevent a custom home hint from requesting a tree walk.
        for hint in tool.instructions where hint.access != .presence {
            for pattern in hint.patterns {
                if hint.scope == .home && pattern.contains("**") { return false }
                let lower = pattern.lowercased()
                guard lower.hasSuffix(".md") || lower.hasSuffix(".mdc")
                      || lower == ".cursorrules" || lower == ".windsurfrules" else { return false }
            }
        }
        for hint in tool.servers where hint.access != .presence {
            let lower = hint.path.lowercased()
            guard lower.hasSuffix(".json") || lower.hasSuffix(".jsonc") || lower.hasSuffix(".toml") else { return false }
        }
        let paths = tool.instructions.filter { $0.access != .presence }.flatMap(\.patterns)
            + tool.servers.filter { $0.access != .presence }.map(\.path)
        return paths.allSatisfy { path in
            !path.lowercased().split(separator: "/").contains { part in
                [".git", ".ssh", ".gnupg", ".aws", ".kube", ".env", "auth.json", ".claude.json",
                 "keychains", ".wallet", "wallets", "credentials", "credentials.json", "wallet.dat", "id_rsa"].contains(part)
                || part.hasPrefix(".env.") || part.hasSuffix(".key") || part.hasSuffix(".pem")
            }
        }
    }
}
