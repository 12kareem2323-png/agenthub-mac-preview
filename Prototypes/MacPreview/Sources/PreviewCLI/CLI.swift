import Foundation
import DemoModel

@main
enum CLI {
    static let usage = """
    agenthub-preview 0.6.0   Offline tools for project instructions

      agenthub-preview doctor                 Check this offline build
      agenthub-preview agents                 List target IDs
      agenthub-preview tasks                  List tasks and rule IDs
      agenthub-preview rules TASK AGENT       Print a Markdown starter
      agenthub-preview rules code codex --add plain --omit verify

    Use --add RULE and --omit RULE to adjust the default set. Use --json
    for structured output. There is no account, network, file or execution
    command. Output goes to standard output. Input is limited to known IDs.
    """
    static func main() {
        var args = Array(CommandLine.arguments.dropFirst())
        let structured = args.contains("--json")
        args.removeAll { $0 == "--json" }
        func send(_ object: [String: Any],_ readable: String,ok:Bool = true) {
            let out = ok ? FileHandle.standardOutput : FileHandle.standardError
            if structured {
                var payload = object
                payload["ok"] = ok
                guard let encoded = try? JSONSerialization.data(withJSONObject:payload,options:[.sortedKeys,.withoutEscapingSlashes]) else {
                    exit(70)
                }
                out.write(encoded + Data([10]))
            } else {
                out.write(Data((readable + (readable.hasSuffix("\n") ? "" : "\n")).utf8))
            }
        }
        func invalid() -> Never {
            send(["error":"invalid_arguments"],"Use agenthub-preview --help for supported commands and IDs.",ok:false)
            exit(64)
        }
        let cmd = args.isEmpty ? "--help" : args.removeFirst()
        if cmd != "rules" && !args.isEmpty { invalid() }
        switch cmd {
        case "help","--help","-h":
            send(["usage":usage],usage)
        case "doctor":
            let ready = (try? StarterSelection().text())?.hasPrefix("# Project instructions") == true
            send(["mode":"offline","version":"0.6.0","authentication":"not_required","builtInTemplates":ready,
                  "network":false,"agents":StarterSelection.targets.count],
                 ready ? "Offline · Ready · Six targets · No account required" : "Templates unavailable",ok:ready)
            if !ready { exit(1) }
        case "agents":
            send(["agents":StarterSelection.targets],StarterSelection.targets.joined(separator:"\n"))
        case "tasks":
            let tasks = Starter.allCases.map { ["id":$0.id,"name":$0.title] }
            let rules = Guardrail.allCases.map { ["id":$0.id,"name":$0.title] }
            let enabled = Guardrail.allCases.filter(Guardrail.defaults.contains).map(\.id)
            let list = (tasks + rules).map { ($0["id"] ?? "") + "\t" + ($0["name"] ?? "") }
            send(["tasks":tasks,"rules":rules,"defaults":enabled],list.joined(separator:"\n"))
        case "rules":
            guard args.count >= 2, args.count <= 2 + Guardrail.allCases.count * 2,
                  let task = Starter(rawValue:args[0]), StarterSelection.targets.contains(args[1]) else { invalid() }
            let target = args[1]
            args.removeFirst(2)
            var options = Guardrail.defaults
            var seen: Set<Guardrail> = []
            while !args.isEmpty {
                guard args.count >= 2,let option = Guardrail(rawValue:args[1]),seen.insert(option).inserted else { invalid() }
                switch args[0] {
                case "--add": options.insert(option)
                case "--omit": options.remove(option)
                default: invalid()
                }
                args.removeFirst(2)
            }
            guard let text = try? task.instructions(for:target,including:options) else { invalid() }
            send(["task":task.id,"agent":target,"markdown":text],text)
        default: invalid()
        }
    }
}
