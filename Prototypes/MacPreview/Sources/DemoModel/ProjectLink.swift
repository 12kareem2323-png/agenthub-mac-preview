import Foundation

package enum ShortcutProblem: LocalizedError, Equatable {
    case name, location, chat, missing, malformed, stale, saving, unavailable, limit
    package var errorDescription: String? {
        switch self {
        case .name: "Give the project a short, unique name. Leave out passwords and keys."
        case .location: "Use a specific folder inside your home or on a mounted drive. In Finder, select it and press Option–Command–C to copy its path."
        case .chat: "Use a local chat ID or a link starting with codex://threads/ followed by the ID."
        case .missing: "Add a project folder path or a local Codex chat."
        case .malformed: "The shortcuts couldn’t be checked. The original list was left alone."
        case .stale: "The list has changed since you opened it. Reopen AgentHub and review the latest version."
        case .saving: "The Mac couldn’t save the shortcut list. Check the space available on this Mac."
        case .unavailable: "Open the current ChatGPT desktop app from OpenAI and try again. AgentHub couldn’t verify its signature."
        case .limit: "Use up to 100 project shortcuts. Keep each name under 100 characters."
        }
    }
}

package enum ProjectSource: String, CaseIterable, Identifiable, Sendable {
    case all = "All", local = "Local", cloud = "Cloud", chat = "Chats"
    package var id: Self { self }
    package func matches(_ item:ProjectLink, query:String) -> Bool {
        switch self {
        case .all: break
        case .local: guard item.folder != nil, item.provider == nil else { return false }
        case .cloud: guard item.provider != nil else { return false }
        case .chat: guard item.thread != nil else { return false }
        }
        let terms = [item.label, item.provider ?? ""].joined(separator:" ")
        return query.split(whereSeparator: \.isWhitespace).allSatisfy { terms.localizedStandardContains(String($0)) }
    }
}

package enum ProjectTask: String, CaseIterable, Identifiable, Sendable {
    case ask = "Ask a question"
    case suggest = "Suggest improvements"
    case change = "Make a change"
    case review = "Review changes"
    package var id: Self { self }
    package var symbol: String {
        switch self {
        case .ask: "bubble.left"
        case .suggest: "lightbulb"
        case .change: "square.and.pencil"
        case .review: "checkmark.rectangle"
        }
    }
    package var prompt: String { text + " Stay in this project. Keep credentials and private data out of the response." }
    package func composed(_ detail:String) throws -> String {
        guard detail.count <= 1_000 else { throw PreviewIssue.large }
        try Lab.guardExample(detail)
        let trimmed = detail.trimmingCharacters(in:.whitespacesAndNewlines)
        return trimmed.isEmpty ? prompt : trimmed + "\n\n" + prompt
    }
    package var text: String {
        switch self {
        case .ask: "Explain how this project works in plain English. Point me to the relevant files. Leave the files unchanged."
        case .suggest: "Suggest three useful improvements. Explain who each would help, what could go wrong and which files are involved. Leave the files unchanged."
        case .change: "Show me the files you plan to change and wait for my approval. After approval, preserve unrelated work, make the smallest useful edit, run relevant checks and show me the result."
        case .review: "Review the latest changes for bugs and privacy issues. Cite the affected files, rank findings by impact and tell me what still needs testing. Leave the files unchanged."
        }
    }
}

package struct ProjectLink: Sendable, Codable, Equatable, Identifiable, Hashable {
    package let label: String
    package let folder: String?
    package let thread: UUID?
    package var id: String { label.lowercased() }
    package init(label: String, folder: String? = nil, thread: UUID? = nil) throws {
        let title = label.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !title.isEmpty, title.count <= 100, title.utf8.count <= 350, Self.plain(title),
              !title.contains("/"), !title.contains("\\"), !title.contains("://") else { throw ShortcutProblem.name }
        if let folder { try Self.checkPath(folder) }
        guard thread != nil || folder != nil else { throw ShortcutProblem.missing }
        self.label = title
        self.folder = folder
        self.thread = thread
    }
    private static func plain(_ s: String) -> Bool {
        do { try Lab.guardExample(s) } catch { return false }
        return !s.unicodeScalars.contains { $0.properties.generalCategory == .control ||
            $0.properties.generalCategory == .lineSeparator || $0.properties.generalCategory == .paragraphSeparator ||
            $0.properties.generalCategory == .format }
    }
    package var provider: String? {
        guard let folder else { return nil }
        let parts = folder.split(separator:"/",omittingEmptySubsequences:false).map(String.init)
        return Self.cloudFolder(parts)
    }
    /// Label the path the person pasted. Do not enumerate cloud accounts, request
    /// provider credentials, fetch a placeholder or claim a path is synchronised.
    private static func cloudFolder(_ c:[String]) -> String? {
        guard c.count >= 7,c[1] == "Users",c[3] == "Library" else { return nil }
        if c[4] == "Mobile Documents",c[5] == "com~apple~CloudDocs" { return "iCloud Drive" }
        guard c[4] == "CloudStorage" else { return nil }
        let provider = c[5].lowercased()
        if provider.hasPrefix("dropbox") { return "Dropbox" }
        if provider.hasPrefix("googledrive") { return "Google Drive" }
        if provider.hasPrefix("onedrive") { return "OneDrive" }
        if provider.hasPrefix("box-") || provider == "box" { return "Box" }
        return "Finder cloud folder"
    }
    private static func checkPath(_ value: String) throws {
        let components = value.split(separator:"/",omittingEmptySubsequences:false).map(String.init)
        let allowedCloud = cloudFolder(components) != nil
        let sensitive: Set<String> = ["private","system","applications","keychains",".ssh",".gnupg",
                                      "wallet.dat","keystore","secrets","private keys","passwords"]
        let top: Set<String> = ["documents","desktop","downloads","music","movies","pictures","public",
                                "users","shared","developer"]
        guard value.utf8.count <= 850, plain(value), components.count >= 4, components[0].isEmpty,
              components[1] == "Users" || components[1] == "Volumes",
              !value.contains("\\"), !value.contains("://"), !value.lowercased().contains("%2e"),
              !value.lowercased().contains("%2f"),
              !components.enumerated().dropFirst().contains(where: { pair in
                  let (i,chunk) = pair
                  let normalized = chunk.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
                  return normalized.isEmpty || (normalized == "library" && !(i == 3 && allowedCloud)) || normalized.hasPrefix(".") || sensitive.contains(normalized) ||
                    normalized.hasSuffix(".app") || normalized.hasSuffix(".key") || normalized.hasSuffix(".pem")
              }),
              !(components.count == 4 && top.contains(components.last?.lowercased() ?? "")),
              !(allowedCloud && components.count == 7 && ["my drive","shared drives"].contains(components.last?.lowercased() ?? "")) else {
            throw ShortcutProblem.location
        }
    }
    package static func parseChat(_ value: String) throws -> UUID? {
        var input = value.trimmingCharacters(in:.whitespacesAndNewlines)
        if input.isEmpty { return nil }
        let prefix = "codex://threads/"
        if input.hasPrefix(prefix) { input.removeFirst(prefix.count) }
        guard let uuid = UUID(uuidString:input), uuid.uuidString.lowercased() == input.lowercased()
        else { throw ShortcutProblem.chat }
        return uuid
    }
    private enum CodingKeys: CodingKey { case label, folder, thread }
    package init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy:CodingKeys.self)
        let t = try fields.decodeIfPresent(String.self, forKey:.thread) ?? ""
        try self.init(label: fields.decode(String.self,forKey:.label),
                      folder: fields.decodeIfPresent(String.self,forKey:.folder), thread: Self.parseChat(t))
    }
    package static func validate(_ list:[ProjectLink]) throws {
        guard list.count <= 100 else { throw ShortcutProblem.limit }
        guard Set(list.map(\.id)).count == list.count else { throw ShortcutProblem.name }
        let encoded = try JSONEncoder().encode(list)
        guard encoded.count <= 64 * 1024 else { throw ShortcutProblem.limit }
    }
    package static func candidates(_ bytes: Data) throws -> [ProjectLink] {
        guard !bytes.isEmpty, bytes.count <= 64 * 1024 else { throw ShortcutProblem.limit }
        guard let list = try? JSONDecoder().decode([ProjectLink].self, from:bytes), !list.isEmpty else {
            throw ShortcutProblem.malformed
        }
        try validate(list)
        return list
    }
}

/// Only documented, fixed destinations can be handed to the verified Mac app.
/// Free text, labels, file contents and secrets are deliberately excluded.
package enum CodexTarget: Sendable, Equatable {
    case connections
    case existing(UUID)
    case draft(ProjectLink, ProjectTask?)

    package func address() throws -> URL {
        let address: String
        switch self {
        case .connections: address = "codex://settings/connections/computer"
        case .existing(let id): address = "codex://threads/" + id.uuidString.lowercased()
        case .draft(let item,let task):
            guard let path = item.folder else { throw ShortcutProblem.location }
            let characters = CharacterSet(charactersIn:"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._~")
            guard let folder = path.addingPercentEncoding(withAllowedCharacters:characters)
            else { throw ShortcutProblem.location }
            if let task {
                guard let prompt = task.prompt.addingPercentEncoding(withAllowedCharacters:characters)
                else { throw ShortcutProblem.malformed }
                address = "codex://new?path=" + folder + "&prompt=" + prompt
            } else {
                address = "codex://new?path=" + folder
            }
        }
        guard let url = URL(string:address), url.scheme == "codex", url.user == nil, url.fragment == nil,
              url.password == nil, url.port == nil else { throw ShortcutProblem.malformed }
        return url
    }
}
