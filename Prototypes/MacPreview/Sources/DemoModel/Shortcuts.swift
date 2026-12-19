import Foundation
import CryptoKit

package struct ShortcutSnapshot: Sendable, Equatable {
    package let entries: [ProjectLink]
    package let previous: [ProjectLink]?
    package let undoCount: Int
    fileprivate let revision: Data?
    package static let empty = ShortcutSnapshot(entries:[],previous:nil,undoCount:0,revision:nil)
}

/// A change is created before the review sheet. The vault also compares the
/// actual on-disk revision under a lock, even if two windows reviewed the same list.
package struct ShortcutChangeSet: Equatable, Sendable {
    package let before: ShortcutSnapshot
    package let after: [ProjectLink]
    package let isUndo: Bool
    package init(before: ShortcutSnapshot, after: [ProjectLink], undo: Bool = false) throws {
        try ProjectLink.validate(after)
        guard before.entries != after, !undo || before.previous == after else { throw ShortcutProblem.stale }
        self.before = before
        self.after = after
        self.isUndo = undo
    }
    package static func edit(_ item:ProjectLink, to replacement:ProjectLink, in state:ShortcutSnapshot) throws -> Self {
        guard let index = state.entries.firstIndex(of:item) else { throw ShortcutProblem.stale }
        var list = state.entries
        list[index] = replacement
        return try Self(before:state,after:list)
    }
    package static func moveFirst(_ item:ProjectLink, in state:ShortcutSnapshot) throws -> Self {
        guard state.entries.contains(item) else { throw ShortcutProblem.stale }
        return try Self(before:state,after:[item] + state.entries.filter { $0 != item })
    }
    package var isReorder: Bool { additions.isEmpty && removals.isEmpty }
    package var isEdit: Bool { additions.count == 1 && removals.count == 1 }
    package var additions: [ProjectLink] { after.filter { !before.entries.contains($0) } }
    package var removals: [ProjectLink] { before.entries.filter { !after.contains($0) } }
}

private struct ShortcutLedger: Codable {
    struct BackupEntry: Codable {
        var createdAt: Date
        var entries: [ProjectLink]
    }
    var format = 1
    var entries: [ProjectLink] = []
    var backups: [BackupEntry] = []
    func snapshot(_ bytes: Data?) -> ShortcutSnapshot {
        ShortcutSnapshot(entries:entries,previous:backups.last?.entries,undoCount:backups.count,
                         revision:bytes.map { Data(SHA256.hash(data:$0)) })
    }
}

package actor ShortcutVault {
    private let root: URL
    private var storage: LocalLedger { LocalLedger(root:root,kind:.projects) }
    // The app only uses the fixed Application Support location in its own sandbox.
    package init() {
        root = URL.applicationSupportDirectory.appending(path:"AgentHub Preview",directoryHint:.isDirectory)
    }
    init(testDirectory: URL) { root = testDirectory }
    #if PREVIEW_QA
    package static var isolatedQA: ShortcutVault {
        ShortcutVault(testDirectory:URL.temporaryDirectory.appending(path:"AgentHub-QA-" + UUID().uuidString))
    }
    #endif

    private func decode(_ data: Data?) throws -> (ShortcutLedger,ShortcutSnapshot) {
        guard let raw = data else { return (ShortcutLedger(),.empty) }
        guard let ledger = try? JSONDecoder().decode(ShortcutLedger.self,from:raw),
              ledger.format == 1, ledger.backups.count <= 50 else { throw ShortcutProblem.malformed }
        try ProjectLink.validate(ledger.entries)
        for record in ledger.backups { try ProjectLink.validate(record.entries) }
        return (ledger,ledger.snapshot(raw))
    }

    package func snapshot() throws -> ShortcutSnapshot {
        try decode(storage.read()).1
    }

    package func approve(_ change: ShortcutChangeSet) throws -> ShortcutSnapshot {
        try commit(change,beforeRename:{})
    }

    // The optional test seam simulates a power loss after fsync and before replacement.
    func commit(_ change: ShortcutChangeSet, beforeRename: @Sendable () throws -> Void) throws -> ShortcutSnapshot {
        try storage.replace(beforeRename:beforeRename) { raw in
            var (ledger,current) = try decode(raw)
            guard current == change.before else { throw ShortcutProblem.stale }
            if change.isUndo {
                guard ledger.backups.last?.entries == change.after else { throw ShortcutProblem.stale }
                ledger.backups.removeLast()
            } else {
                ledger.backups.append(.init(createdAt: Date(),entries:ledger.entries))
                ledger.backups = Array(ledger.backups.suffix(50))
            }
            ledger.entries = change.after
            let bytes = try JSONEncoder().encode(ledger)
            return (bytes,ledger.snapshot(bytes))
        }
    }
}
