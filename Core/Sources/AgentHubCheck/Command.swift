import AgentHubCatalog
import AgentHubCore
import Foundation

@main enum CheckCommand {
    static let help = """
    agenthub-check [--json] COMMAND

      doctor                           Verify the offline reader and eight reviewed tool entries.
      tools [ID]                       List tool IDs or see config formats for one tool.
      validate FORMAT                  Check a document from stdin, up to 1 MiB.
      preview TOOL NUMBER on|off [--insert]
                                       Inspect a switch by server number in source order, starting at 1.

    Formats: json, jsonc, toml, markdown, registry, gemini-enablement.
    Preview tools: codex (TOML), antigravity (JSON). An absent switch needs --insert.
    Only use synthetic inputs for this review build. No login, file lookup, network, command execution
    or writes. Standard output contains a summary only. Diagnostics go to standard error.
    """

    private enum Failure: Error { case usage, read, interrupted }

    private static func input() throws -> Data {
        guard isatty(STDIN_FILENO) == 0 else { throw Failure.usage }
        var data = Data()
        let limit = ConfigDocument.byteLimit
        let stream = FileHandle.standardInput
        while let chunk = try stream.read(upToCount: min(65536, limit + 1 - data.count)), !chunk.isEmpty {
            data.append(chunk)
            if data.count > limit { throw Failure.read }
        }
        return data
    }

    static func main() {
        var args = Array(CommandLine.arguments.dropFirst())
        let json = args.first == "--json"
        if json { args.removeFirst() }
        func send(_ message: String, _ values: [String: Any], code: Int32 = 0) -> Never {
            let stream = code == 0 ? FileHandle.standardOutput : .standardError
            do {
                if json {
                    var payload = values
                    payload["ok"] = code == 0
                    let bytes = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys, .withoutEscapingSlashes])
                    try stream.write(contentsOf: bytes + Data([10]))
                } else { try stream.write(contentsOf: Data((message + "\n").utf8)) }
                exit(code)
            } catch { exit(74) }
        }
        do {
            if args.isEmpty || args == ["--help"] || args == ["help"] || args == ["-h"] {
                send(help, ["usage":help])
            }
            if args.first == "validate", args.count == 2 {
                let mode = args[1]
                guard ConfigFormat(rawValue: mode) != nil || ["registry","gemini-enablement"].contains(mode)
                else { throw Failure.usage }
                let bytes = try input()
                switch mode {
                case "registry": _ = try ToolRegistry(reviewed: bytes)
                case "gemini-enablement": _ = try EnablementMap(bytes)
                default:
                    guard let format = ConfigFormat(rawValue: mode) else { throw Failure.usage }
                    let parsed = try ConfigDocument(bytes, format: format)
                    guard parsed.serialized() == bytes else { throw Failure.interrupted }
                }
                send("Valid \(mode) · \(bytes.count) bytes · nothing written", ["format":mode, "bytes":bytes.count, "written":false])
            }
            let registry = try AgentHubCatalog.bundled()
            if args == ["doctor"] {
                let test = Data(#"{"example":true}"#.utf8)
                let example = try ConfigDocument(test, format: .json)
                guard example.serialized() == test, registry.tools.count == 8 else { throw Failure.interrupted }
                send("Offline reader ready · \(registry.tools.count) tools", [
                    "version":"0.1.0", "mode":"review-only", "tools":registry.tools.count,
                    "network":false, "login":false, "writes":false, "maxBytes":ConfigDocument.byteLimit
                ])
            }
            if args == ["tools"] {
                let ids = registry.tools.map(\.id)
                send(ids.joined(separator: "\n"), ["ids": ids])
            }
            guard args.count >= 2, let tool = registry.tools.first(where: { $0.id == args[1] })
            else { throw Failure.usage }
            if args.count == 2, args.first == "tools" {
                let formats = Set(tool.servers.filter { $0.access != .presence }.map(\.format.rawValue)).sorted()
                send("\(tool.id) · \(formats.joined(separator: ", "))", ["id":tool.id, "formats":formats])
            }
            guard args.first == "preview", (args.count == 4 || (args.count == 5 && args[4] == "--insert")),
                  let ordinal = Int(args[2]), (1...512).contains(ordinal), args[2] == String(ordinal),
                  args[3] == "on" || args[3] == "off", tool.switching.method == "boolean",
                  let key = tool.switching.field, let field = SwitchField(rawValue: key),
                  let rule = tool.servers.first(where: { $0.scope == .project && $0.access == .candidate }),
                  let map = rule.serverPath else { throw Failure.usage }
            let doc = try ConfigDocument(input(), format: rule.format)
            let diff = try doc.previewSwitch(in: map, ordinal: ordinal, field: field,
                                            enabled: args[3] == "on", insertIfAbsent: args.count == 5)
            send("Preview · line \(diff.line) · \(diff.removedBytes) bytes out, \(diff.insertedBytes) in · nothing written",
                 ["line":diff.line, "removed":diff.removedBytes, "inserted":diff.insertedBytes, "written":false])
        } catch let issue as RegistryProblem {
            send(issue.localizedDescription, ["error":issue.layer.rawValue, "line":issue.line], code: 65)
        } catch let issue as ConfigIssue {
            send(issue.localizedDescription, ["error":issue.code.rawValue, "line":issue.line], code: 65)
        } catch Failure.usage {
            send("Check arguments and pipe input to stdin. See --help.", ["error":"invalid_arguments"], code: 64)
        } catch Failure.read {
            send("The document exceeds 1 MiB.", ["error":"limit"], code: 65)
        } catch {
            send("Couldn’t read the input or the bundled tool list.", ["error":"unavailable"], code: 74)
        }
    }
}
