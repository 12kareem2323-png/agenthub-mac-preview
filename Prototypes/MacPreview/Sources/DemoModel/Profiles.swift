import Foundation
import CryptoKit

package enum ProfileIssue: LocalizedError {
    case invalid, duplicate, limit, stale
    package var errorDescription: String? {
        switch self {
        case .invalid: "Use a short nickname and optional workspace. Leave out email addresses, keys, passwords and links."
        case .duplicate: "That account and workspace are already in the list. Give each connection a distinct nickname."
        case .limit: "Use up to 32 account names, with one name per line."
        case .stale: "The list changed or could not be verified. Reopen Accounts to check it."
        }
    }
}

extension ProjectLink {
    /// No path or thread identifier is copied to the account ledger.
    private func routeDigest(_ path:String) -> String {
        let raw = path + "\u{0}" + (thread?.uuidString ?? "")
        return SHA256.hash(data:Data(raw.utf8)).map { String(format:"%02x",$0) }.joined()
    }
    // A shortcut label may change. Its folder and chat determine its account.
    package func sharesAccountRoute(with other:ProjectLink) -> Bool {
        folder == other.folder && thread == other.thread
    }
    package var routeKey:String { routeDigest((folder ?? "").precomposedStringWithCanonicalMapping) }
    fileprivate var routeKeys:Set<String> {
        let original = folder ?? ""
        var keys = [routeDigest(original)]
        // Older releases hashed the literal UTF-8 bytes. Compare byte views,
        // since Swift strings compare equal for canonical Unicode variants.
        if !original.utf8.allSatisfy({ $0 < 128 }) {
            for spelling in [original.precomposedStringWithCanonicalMapping,original.decomposedStringWithCanonicalMapping]
                where !original.utf8.elementsEqual(spelling.utf8) {
                keys.append(routeDigest(spelling))
            }
        }
        return Set(keys)
    }
}

package struct AccountLabel: Codable, Identifiable, Sendable, Equatable, Hashable {
    package let id:UUID
    package let name:String
    package let workspace:String
    package var caption:String { workspace.isEmpty ? name : name + " · " + workspace }

    package init(id:UUID = UUID(), name:String, workspace:String = "") throws {
        self.id = id
        self.name = try Self.checked(name)
        self.workspace = workspace.trimmingCharacters(in:.whitespaces).isEmpty ? "" : try Self.checked(workspace)
    }

    private static func checked(_ raw:String) throws -> String {
        let value = raw.trimmingCharacters(in:.whitespaces).precomposedStringWithCanonicalMapping
        guard (1...36).contains(value.count), value.utf8.count <= 144,
              value.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0)
                  || CharacterSet.nonBaseCharacters.contains($0) || " .&'-_()".unicodeScalars.contains($0) }),
              value.unicodeScalars.contains(where: { CharacterSet.alphanumerics.contains($0) }),
              value.range(of:#"(?i)\b(?:password|passwd|secret|bearer|token|mnemonic|api[ _-]?key|seed phrase|recovery phrase)\b|[a-z0-9_-]{28,}|^eyJ|^sk-"#,options:.regularExpression) == nil,
              (try? Lab.guardExample(value)) != nil else { throw ProfileIssue.invalid }
        return value
    }

    /// Accept names only. There is deliberately no token-file or browser-cookie importer.
    package static func parse(_ input:String) throws -> [Self] {
        guard input.utf8.count <= 8192 else { throw ProfileIssue.limit }
        let lines = input.replacingOccurrences(of:"\r\n",with:"\n").split(separator:"\n")
        guard !lines.isEmpty, lines.count <= 32 else { throw ProfileIssue.limit }
        // A paste may contain one recovery word per line or a code split
        // across two rows. Validate the whole paste and then each name.
        let joined = lines.joined(separator:" ")
        guard (try? Lab.guardExample(joined)) != nil else { throw ProfileIssue.invalid }
        return try lines.map { row in
            let parts = row.split(separator:"|",omittingEmptySubsequences:false)
            guard parts.count == 1 || parts.count == 2 else { throw ProfileIssue.invalid }
            return try Self(name:String(parts[0]),workspace:parts.count == 2 ? String(parts[1]) : "")
        }
    }
}

package struct ProfileBook: Codable, Equatable, Sendable {
    package private(set) var items:[AccountLabel] = []
    package private(set) var routing = AccountRoutingConfiguration.empty
    package init() {}
    private func rules(for item:ProjectLink) -> [DirectoryAccountRule] {
        guard !routing.directoryRules.isEmpty else { return [] }
        let keys = item.routeKeys
        return routing.directoryRules.filter { keys.contains($0.directory) }
    }
    package func hasAccountRule(for item:ProjectLink) -> Bool { !rules(for:item).isEmpty }
    package func hasRoutingConflict(for item:ProjectLink) -> Bool {
        Self.disagree(rules(for:item))
    }
    private static func disagree(_ matches:[DirectoryAccountRule]) -> Bool {
        guard let first = matches.first else { return false }
        return matches.dropFirst().contains { $0.accountIDs.first != first.accountIDs.first }
    }
    package func active(_ item:ProjectLink? = nil) -> UUID? {
        guard let item else { return routing.selected(for:nil) }
        let matches = rules(for:item)
        guard let first = matches.first else { return routing.selected(for:nil) }
        // Explicitly unassigned and contradictory legacy rules both suppress
        // fallback to the person's default identity.
        return Self.disagree(matches) ? nil : first.accountIDs.first
    }

    package func changing(_ change:ProfileEdit) throws -> ProfileBook {
        var copy = self
        switch change {
        case .add(let names): copy.items += names
        case .rename(let account):
            guard let i = items.firstIndex(where:{$0.id == account.id}) else { throw ProfileIssue.stale }
            copy.items[i] = account
        case .remove(let id):
            guard items.contains(where:{$0.id == id}) else { throw ProfileIssue.stale }
            copy.items.removeAll { $0.id == id }
            copy.routing = routing.removingAccount(id:id)
        case .select(let id, let project):
            let matches = project.map { rules(for:$0) } ?? []
            if matches.isEmpty {
                copy.routing = try routing.choosing(id,project:project?.routeKey)
            } else {
                // Only an explicit choice reconciles disagreement. Keep all
                // previous rule IDs and histories readable by earlier builds.
                for rule in matches {
                    copy.routing = try copy.routing.choosing(id,project:rule.directory)
                }
            }
        case .inherit(let item):
            let keys = item.routeKeys
            copy.routing.directoryRules.removeAll { keys.contains($0.directory) }
        case .top(let id):
            guard let account = items.first(where:{$0.id == id}) else { throw ProfileIssue.stale }
            copy.items = [account] + items.filter { $0.id != id }
        }
        try copy.validate()
        return copy
    }

    func validate() throws {
        guard items.count <= 32, routing.directoryRules.count <= 500 else { throw ProfileIssue.limit }
        var seen = Set<String>()
        for item in items {
            guard try AccountLabel(id:item.id,name:item.name,workspace:item.workspace) == item else { throw ProfileIssue.invalid }
            let key = item.caption.folding(options:[.caseInsensitive,.widthInsensitive],locale:Locale(identifier:"en_US_POSIX"))
            guard seen.insert(key).inserted else { throw ProfileIssue.duplicate }
        }
        let ids = Set(items.map(\.id))
        guard ids.count == items.count else { throw ProfileIssue.invalid }
        try routing.validate(knownAccountIDs:ids)
    }
}

package enum ProfileEdit: Sendable {
    case add([AccountLabel]), rename(AccountLabel), remove(UUID), select(UUID?,ProjectLink?), inherit(ProjectLink), top(UUID)
}

package struct ProfileSnapshot: Sendable, Equatable {
    package let book:ProfileBook
    package let previous:ProfileBook?
    fileprivate let revision:Data?
    package static let empty = Self(book:.init(),previous:nil,revision:nil)
}

package struct ProfileChangeSet: Sendable {
    package let before:ProfileSnapshot
    package let after:ProfileBook
    package let undo:Bool
    package init(before:ProfileSnapshot, after:ProfileBook, undo:Bool = false) throws {
        try after.validate()
        guard before.book != after, !undo || after == before.previous else { throw ProfileIssue.stale }
        self.before = before
        self.after = after
        self.undo = undo
    }
    package var removedIDs:Set<UUID> { Set(before.book.items.map(\.id)).subtracting(after.items.map(\.id)) }
}

package actor ProfileVault {
    private let storage:LocalLedger
    private struct History: Codable {
        struct BackupEntry: Codable {
            let date:Date
            let book:ProfileBook
        }
        var version = 1
        var book = ProfileBook()
        var backups:[BackupEntry] = []
        func current(_ data:Data) -> ProfileSnapshot {
            ProfileSnapshot(book:book,previous:backups.last?.book,revision:Data(SHA256.hash(data:data)))
        }
    }

    package init() {
        #if PREVIEW_QA
        let root = URL.temporaryDirectory.appending(path:"AgentHub-AccountTests-" + UUID().uuidString)
        #else
        let root = URL.applicationSupportDirectory.appending(path:"AgentHub Preview",directoryHint:.isDirectory)
        #endif
        storage = LocalLedger(root:root,kind:.accounts)
    }
    init(testDirectory:URL) { storage = LocalLedger(root:testDirectory,kind:.accounts) }

    private func decoded(_ raw:Data?) throws -> (History,ProfileSnapshot) {
        guard let raw else { return (History(),.empty) }
        guard let history = try? JSONDecoder().decode(History.self,from:raw),
              history.version == 1, history.backups.count <= 25 else { throw ProfileIssue.stale }
        try history.book.validate()
        for backup in history.backups { try backup.book.validate() }
        return (history,history.current(raw))
    }

    package func load() throws -> ProfileSnapshot { try decoded(storage.read()).1 }
    package func approve(_ change:ProfileChangeSet) throws -> ProfileSnapshot {
        try storage.replace { bytes in
            var (history,current) = try decoded(bytes)
            guard current == change.before else { throw ProfileIssue.stale }
            if change.undo {
                guard history.backups.last?.book == change.after else { throw ProfileIssue.stale }
                history.backups.removeLast()
            } else {
                history.backups.append(.init(date:Date(),book:history.book))
                history.backups = Array(history.backups.suffix(25))
            }
            history.book = change.after
            let data = try JSONEncoder().encode(history)
            return (data,history.current(data))
        }
    }
}
