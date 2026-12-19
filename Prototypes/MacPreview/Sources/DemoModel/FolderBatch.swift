import Foundation

/// A paste from Finder is text only. No file existence checks, URL resolution,
/// folder enumeration or access grants. A stale list still fails in ShortcutVault.
package struct FolderBatch: Sendable {
    package struct Row: Identifiable, Sendable {
        package let line: Int
        package let folder: String
        package let name: String
        package let provider: String?
        package var id: Int { line }
    }
    package struct Omission: Identifiable, Sendable {
        package enum Reason: String, Sendable {
            case saved = "Already in your projects"
            case repeated = "Repeated in this list"
            case invalid = "Use a full path to a project folder"
        }
        package let line: Int
        package let reason: Reason
        package var id: Int { line }
    }
    package enum Problem: LocalizedError, Equatable {
        case empty, large, tooMany, emptySelection
        package var errorDescription: String? {
            switch self {
            case .empty: "Paste at least one folder path, one per line."
            case .large: "This paste is too large. Try a smaller group of folders."
            case .tooMany: "Review up to 100 folders at a time."
            case .emptySelection: "Select at least one folder to save."
            }
        }
    }

    package static let byteLimit = 65_536
    package let rows: [Row]
    package let omissions: [Omission]
    package let before: ShortcutSnapshot

    package static func suggestedName(for path: String) -> String? {
        guard path.utf8.count <= 850, let title = path.split(separator: "/").last else { return nil }
        return try? ProjectLink(label: String(title),folder: path).label
    }

    package init(text: String, before: ShortcutSnapshot) throws {
        guard text.utf8.count <= Self.byteLimit else { throw Problem.large }
        var used = Set(before.entries.map(\.id))
        let saved = Set(before.entries.compactMap(\.folder))
        var seen = Set<String>()
        var nextSuffix: [String:Int] = [:]
        var rows: [Row] = []
        var skipped: [Omission] = []
        // Keep the exact characters Finder provided, including spaces in file names.
        // Only ordinary CR, LF and CRLF split paths. Other controls fail validation.
        let input = text.replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n")
        for (offset,raw) in input.split(separator:"\n",omittingEmptySubsequences:false).enumerated() {
            guard !raw.allSatisfy({ $0 == " " || $0 == "\t" }) else { continue }
            guard rows.count + skipped.count < 100 else { throw Problem.tooMany }
            let line = offset + 1
            let path = String(raw)
            guard let validated = try? ProjectLink(label:"Project",folder:path) else {
                skipped.append(Omission(line:line,reason:.invalid))
                continue
            }
            if saved.contains(path) || !seen.insert(path).inserted {
                skipped.append(Omission(line:line,reason:saved.contains(path) ? .saved : .repeated))
                continue
            }
            let base = Self.suggestedName(for:path) ?? "Project \(line)"
            var name = base
            let key = base.lowercased()
            var suffix = nextSuffix[key] ?? 2
            while used.contains(name.lowercased()) {
                let end = " \(suffix)"
                let candidate = String(base.prefix(100 - end.count)) + end
                name = (try? ProjectLink(label:candidate,folder:path).label) ?? "Project \(line) \(suffix)"
                suffix += 1
            }
            nextSuffix[key] = suffix
            used.insert(name.lowercased())
            rows.append(Row(line:line,folder:path,name:name,provider:validated.provider))
        }
        guard !rows.isEmpty || !skipped.isEmpty else { throw Problem.empty }
        self.before = before
        self.rows = rows
        self.omissions = skipped
    }

    /// A long edit never turns into a shorter, seemingly valid name.
    /// Keep the last good input but block those rows until resolved.
    package struct Edits:Sendable {
        package init() {}
        private var names = [Int:String]()
        private var rejected = Set<Int>()
        private var versions = [Int:Int]()
        package func version(for row:Row) -> Int { versions[row.line] ?? 0 }
        package func name(for row:Row) -> String { names[row.line] ?? row.name }
        package mutating func update(_ text:String,for row:Row) {
            guard text.utf8.count <= 350 && text.count <= 100 else {
                rejected.insert(row.line)
                versions[row.line,default:0] &+= 1
                return
            }
            rejected.remove(row.line)
            names[row.line] = text
        }

        package func issues(in batch:FolderBatch,selecting lines:Set<Int>) -> [Int:String] {
            var issues = [Int:String]()
            var used = Set(batch.before.entries.map(\.id))
            for row in batch.rows where lines.contains(row.line) {
                if rejected.contains(row.line) {
                    issues[row.line] = "Name too long. Use a shorter name or reset it."
                    continue
                }
                let label = name(for:row).trimmingCharacters(in:.whitespacesAndNewlines)
                if names[row.line] != nil && (try? ProjectLink(label:label,folder:row.folder)) == nil {
                    issues[row.line] = "Use a short name without paths or private details."
                } else if !used.insert(label.lowercased()).inserted {
                    issues[row.line] = "This name is in use. Choose another."
                }
            }
            return issues
        }

        package func plan(in batch:FolderBatch,selecting lines:Set<Int>) throws -> ShortcutChangeSet {
            guard rejected.isDisjoint(with:lines) else { throw ShortcutProblem.name }
            return try batch.plan(selecting:lines,names:names)
        }
    }

    package func plan(selecting lines: Set<Int>, names: [Int:String]) throws -> ShortcutChangeSet {
        guard !lines.isEmpty else { throw Problem.emptySelection }
        guard lines.isSubset(of:Set(rows.map(\.line))) else { throw ShortcutProblem.stale }
        let additions = try rows.filter { lines.contains($0.line) }.map {
            try ProjectLink(label:names[$0.line] ?? $0.name,folder:$0.folder)
        }
        return try ShortcutChangeSet(before:before,after:before.entries + additions)
    }
}
