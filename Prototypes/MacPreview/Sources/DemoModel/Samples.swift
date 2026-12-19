import Foundation

/// All input to this target is invented and bundled. There are no file, process or network services.
package enum Profile: String, CaseIterable, Decodable, Sendable {
    case work, personal
    package var label: String { rawValue.capitalized }
    package var symbol: String { self == .work ? "briefcase.fill" : "person.fill" }
}

package enum PreviewIssue: Error, LocalizedError, Equatable {
    case damaged, invalid, unchanged, unsupported, missing, stale, consent, sensitive, controls, large
    package var errorDescription: String? {
        switch self {
        case .damaged: "The bundled examples are incomplete. Open a fresh copy of AgentHub Preview."
        case .invalid: "Check the sample fields and choose a valid option, then try again."
        case .unchanged: "The preview already matches this version. Edit something first."
        case .unsupported: "This client owns its switch. Use the client's own settings for a real change."
        case .missing: "That example is unavailable in this project. Choose another item."
        case .stale: "The workspace changed after this preview opened. Review the change again."
        case .consent: "Review and confirm each existing sample file before replacing it."
        case .sensitive: "This looks like a credential. Remove private values and try again."
        case .large: "Use at most 32 KB and 1,500 lines of text per input."
        case .controls: "Hidden control characters can disguise a change. Remove them before continuing."
        }
    }
}

package struct Agent: Identifiable, Equatable, Sendable {
    package let id, name, config, method: String
    package let field: String?
    package let off: Bool?
    package let stateFile: String?
    package let format: String
    package let map: String
    package let candidate: Bool
    package var shortName: String {
        switch id {
        case "codex": "Codex"
        case "antigravity": "Antigravity"
        case "cursor": "Cursor"
        default: name
        }
    }
    package var canToggle: Bool {
        candidate && ["boolean", "native-file", "sidecar-proposal"].contains(method)
    }
    package var switchNote: String {
        switch method {
        case "boolean": "Change only the \(field ?? "state") flag for this server in \(shortName)."
        case "vendor-list": "Claude Code keeps this choice with account state. Use /mcp in Claude Code."
        case "native-file": "This example uses a separate state file. Other projects can share the same name."
        case "sidecar-proposal": "Try holding this definition separately and restoring it without losing its settings."
        default: "This configuration is available for inspection only."
        }
    }
}

private struct Catalogue: Decodable {
    struct Entry: Decodable {
        struct Config: Decodable {
            let scope, path, format, access: String
            let serverPath: [String]?
        }
        struct Switching: Decodable {
            let method: String
            let field, homeFile: String?
            let off: Bool?
        }
        let id, displayName: String
        let servers: [Config]
        let switching: Switching
        var agent: Agent? {
            guard let source = servers.first(where: { $0.scope == "project" }) ?? servers.first,
                  source.access != "presence", let key = source.serverPath?.first else { return nil }
            return Agent(id: id, name: displayName,
                         config: (source.scope == "home" ? "~/" : "") + source.path,
                         method: switching.method, field: switching.field, off: switching.off,
                         stateFile: switching.homeFile.map { "~/" + $0 }, format: source.format,
                         map: key, candidate: source.access == "candidate")
        }
    }
    let schemaVersion: Int
    let mode: String
    let tools: [Entry]
}

package struct Server: Identifiable, Equatable, Sendable {
    package let key, name, symbol, tone, summary: String
    package let agent: Agent
    package var endpoint: String
    package var args: [String]
    package let keys: [String]
    package var enabled: Bool
    package var id: String { key + ":" + agent.id }
    package var remote: Bool { endpoint.contains("://") }
    package var transport: String { remote ? "HTTP" : "stdio" }

    package var findings: [String] {
        var flags: [String] = []
        let program = endpoint.split(separator: "/").last.map(String.init) ?? endpoint
        if remote && !endpoint.hasPrefix("https://") {
            flags.append("An unencrypted HTTP address can expose data in transit.")
        }
        if ["sh","zsh","bash","fish"].contains(program) && args.contains(where: { $0.hasPrefix("-") && $0.contains("c") }) {
            flags.append("This command gives a shell permission to interpret a string.")
        }
        if !remote && ["/tmp/","/var/tmp/","/private/tmp/","/private/var/tmp/"].contains(where: endpoint.hasPrefix) {
            flags.append("A program in a temporary folder could be changed by someone else.")
        }
        let pieces = args.joined(separator: " ")
        if (pieces.contains("curl ") || pieces.contains("wget ")) && pieces.contains("|") {
            flags.append("Downloaded data could be passed straight into another program.")
        }
        if ["npx", "uvx"].contains(program) {
            let package = args.first(where: { !$0.hasPrefix("-") }) ?? ""
            if package.range(of: #"(?:@|==)\d+\.\d+\.\d+$"#, options: .regularExpression) == nil {
                flags.append("No exact package version is set. A later release could change what runs.")
            }
        }
        return flags
    }

    package var configExcerpt: String {
        // A small example string only. This never edits an actual client document.
        let quote: (String) -> String = { value in
            guard let bytes = try? JSONEncoder().encode(value) else { return "\"\"" }
            return String(decoding: bytes, as: UTF8.self).replacingOccurrences(of: "\\/", with: "/")
        }
        let arguments = "[" + args.map(quote).joined(separator: ", ") + "]"
        if agent.format == "toml" {
            var lines = ["[\(agent.map).\(key)]"]
            if remote {
                lines.append("url = \(quote(endpoint))")
            } else {
                lines += ["command = \(quote(endpoint))", "args = \(arguments)"]
            }
            if !keys.isEmpty {
                lines += ["env_vars = [" + keys.map(quote).joined(separator: ", ") + "]"]
            }
            if let flag = agent.field, let off = agent.off {
                lines.append("\(flag) = \(enabled ? !off : off)")
            }
            return lines.joined(separator: "\n")
        }
        if !enabled && agent.method == "sidecar-proposal" {
            return "{ \"\(agent.map)\": {} }\n\nDefinition held in the demo workspace."
        }
        var fields: [String] = []
        if remote {
            if agent.id == "claude-code" { fields.append("\"type\": \"http\"") }
            let urlKey = agent.id == "gemini-cli" ? "httpUrl" : (agent.id == "antigravity" ? "serverUrl" : "url")
            fields.append("\"\(urlKey)\": \(quote(endpoint))")
        } else {
            fields += ["\"command\": \(quote(endpoint))", "\"args\": \(arguments)"]
        }
        if agent.method == "boolean", let flag = agent.field, let off = agent.off {
            fields.append("\"\(flag)\": \(enabled ? !off : off)")
        }
        return "{\n  \"\(agent.map)\": {\n    \"\(key)\": {\n      " +
            fields.joined(separator: ",\n      ") + "\n    }\n  }\n}"
    }

    package var stateExcerpt: String {
        guard agent.method == "native-file" else { return configExcerpt }
        return enabled ? "{}" : "{\n  \"\(key)\": { \"enabled\": false }\n}"
    }
}

package struct Rule: Decodable, Equatable, Identifiable, Sendable {
    package let id, path, label: String
    package let agents: [String]
    package var body: String
    package var managed = false
    enum CodingKeys: String, CodingKey { case id, path, label, agents, body }
    package var name: String { String(path.split(separator: "/").last ?? "") }
}

package struct Folder: Decodable, Equatable, Identifiable, Sendable {
    package let id, title, symbol, tone, label: String
    package var linked: Bool
    package let items: [String]
}

package struct Question: Decodable, Equatable, Identifiable, Sendable {
    package let id, title, prompt, agent, symbol, tone: String
    package let options: [String]
    package var answer: String?
}

package struct Project: Equatable, Identifiable, Sendable {
    package let id, name, summary: String
    package let profile: Profile
    package var servers: [Server]
    package var documents: [Rule]
    package var folders: [Folder]
    package var questions: [Question]
    package var master: String
    package var pending: Int { questions.filter { $0.answer == nil }.count }
    package var enabledCount: Int { servers.filter(\.enabled).count }
    package var groupedServers: [Server] {
        var seen: Set<String> = []
        return servers.filter { seen.insert($0.key).inserted }
    }
    package func server(_ id: String) -> Server? { servers.first { $0.id == id } }
    package func definitions(_ key: String) -> [Server] { servers.filter { $0.key == key } }
}

private struct Examples: Decodable {
    struct Seed: Decodable {
        let id, name, summary: String
        let profile: Profile
    }
    struct Service: Decodable {
        let key, name, symbol, tone, summary, endpoint: String
        let args, keys, agents: [String]
        let enabled: Bool
    }
    let projects: [Seed]
    let servers: [Service]
    let documents: [Rule]
    let master: String
    let folders: [Folder]
    let questions: [Question]
}

struct Fixtures {
    let catalog: [Agent]
    let projects: [Project]

    init(registry: Data, examples: Data) throws {
        let decoder = JSONDecoder()
        let bundle = try decoder.decode(Catalogue.self, from: registry)
        let values = try decoder.decode(Examples.self, from: examples)
        let agents = bundle.tools.compactMap(\.agent)
        guard bundle.schemaVersion == 1, bundle.mode == "review-only",
              agents.count == bundle.tools.count, Set(agents.map(\.id)).count == agents.count,
              !values.documents.isEmpty, !values.folders.isEmpty,
              Set(values.documents.map(\.id)).count == values.documents.count,
              Set(values.projects.map(\.id)).count == values.projects.count,
              Set(values.folders.map(\.id)).count == values.folders.count,
              Set(values.questions.map(\.id)).count == values.questions.count,
              values.questions.allSatisfy({ Set($0.options).count == $0.options.count }),
              values.folders.allSatisfy({ Set($0.items).count == $0.items.count }),
              values.documents.map(\.id) == ["codex","claude-code","gemini-cli","cursor"],
              Set(values.servers.map(\.key)).count == values.servers.count,
              !values.servers.isEmpty, values.servers.allSatisfy({ !$0.agents.isEmpty }),
              values.projects.count <= 16, values.servers.count <= 64, agents.count <= 32,
              values.folders.count <= 32, values.questions.count <= 64,
              Set(values.projects.map(\.profile)) == Set(Profile.allCases),
              !values.questions.isEmpty, values.questions.allSatisfy({ !$0.options.isEmpty }) else {
            throw PreviewIssue.damaged
        }
        try Lab.guardExample(values.master)
        for rule in values.documents { try Lab.guardExample(rule.body) }
        for server in values.servers { try Lab.guardExample(([server.endpoint] + server.args).joined(separator: " ")) }
        catalog = agents
        projects = try values.projects.enumerated().map { number, item in
            let storage = try values.servers.flatMap { service in
                try service.agents.map { id in
                    guard let agent = agents.first(where: { $0.id == id }) else { throw PreviewIssue.damaged }
                    let on = number == 0 ? service.enabled :
                        (item.profile == .personal ? ["files","notes"].contains(service.key) :
                            ["files","docs","db"].contains(service.key))
                    return Server(key: service.key, name: service.name, symbol: service.symbol,
                                  tone: service.tone, summary: service.summary, agent: agent,
                                  endpoint: service.endpoint, args: service.args,
                                  keys: service.keys, enabled: on)
                }
            }
            guard !storage.isEmpty, Set(storage.map(\.id)).count == storage.count else {
                throw PreviewIssue.damaged
            }
            var docs = values.documents
            docs[0].body = "# \(item.name)\n\n\(item.summary)\n\n" +
                String(docs[0].body.drop(while: { $0 != "\n" })).trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
            var folders = values.folders
            if item.profile == .personal {
                for i in folders.indices { folders[i].linked = ["google", "icloud"].contains(folders[i].id) }
            }
            return Project(id: item.id, name: item.name, summary: item.summary, profile: item.profile,
                           servers: storage, documents: docs, folders: folders, questions: values.questions,
                           master: values.master)
        }
    }
}
