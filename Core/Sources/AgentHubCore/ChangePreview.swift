import ConfCore
import Foundation

public enum SwitchField: String, Codable, Sendable {
    case enabled, disabled
    func stored(_ state: Bool) -> Bool { self == .enabled ? state : !state }
}

/// This is the only serialisable representation of a byte edit. It contains no project text.
public struct DiffSummary: Codable, Equatable, Sendable {
    public let line: Int
    public let byteOffset: Int
    public let removedBytes: Int
    public let insertedBytes: Int
}

/// A single immutable, reversible in-memory edit. There is no filesystem or execute method.
public struct ChangePreview: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    private let original: Data
    private let candidate: Data
    public let diff: DiffSummary
    public var description: String { "ChangePreview(line \(diff.line), contents hidden)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: [:]) }

    init(_ doc: ConfigDocument, range: Range<Int>, replacement: String, expected: Value) throws(ConfigIssue) {
        let original = doc.source
        let bytes = Data(replacement.utf8)
        guard range.lowerBound >= 0, range.upperBound <= original.count else { throw ConfigIssue(.unsupported) }
        guard original.count - range.count + bytes.count <= ConfigDocument.byteLimit else { throw ConfigIssue(.limit) }
        var candidate = original
        candidate.replaceSubrange(range, with: bytes)
        guard candidate != original else { throw ConfigIssue(.unchanged) }
        let checked = try ConfigDocument(candidate, format: doc.format)
        guard let result = checked.parsed, result.rootValue == expected,
              candidate.prefix(range.lowerBound) == original.prefix(range.lowerBound),
              candidate.suffix(original.count - range.upperBound) == original.suffix(original.count - range.upperBound)
        else { throw ConfigIssue(.unsupported) }
        self.original = original
        self.candidate = candidate
        let line = 1 + original.prefix(range.lowerBound).reduce(0) { $0 + ($1 == 10 ? 1 : 0) }
        diff = DiffSummary(line: line, byteOffset: range.lowerBound, removedBytes: range.count, insertedBytes: bytes.count)
    }

    public func preview(against bytes: Data) throws(ConfigIssue) -> Data {
        guard bytes == original else { throw ConfigIssue(.conflict) }
        return candidate
    }

    /// Restores even an absent key, a BOM or a final newline. Never infer the original from the new value.
    public func revert(against bytes: Data) throws(ConfigIssue) -> Data {
        guard bytes == candidate else { throw ConfigIssue(.conflict) }
        return original
    }
}

extension ConfigDocument {
    private func serverInfo(_ map: [String], _ server: String) throws(ConfigIssue) -> (ConfDocument, ValuePath, Table) {
        guard let parsed, !map.isEmpty, map.count <= 6, !server.isEmpty,
              (map + [server]).allSatisfy({ !$0.isEmpty && $0.utf8.count <= 512 })
        else { throw ConfigIssue(.unsupported) }
        let path = (map + [server]).map(PathSegment.key)
        guard let node = parsed.rootValue.value(at: path) else { throw ConfigIssue(.missing) }
        guard case .table(let table) = node else { throw ConfigIssue(.type) }
        return (parsed, path, table)
    }

    /// The caller chooses the reviewed field explicitly. A missing field requires a second,
    /// explicit choice because the default state can differ between tools.
    public func planSwitch(in map: [String], server: String, field: SwitchField, enabled: Bool,
                           insertIfAbsent: Bool = false) throws(ConfigIssue) -> ChangePreview {
        let (tree, path, table) = try serverInfo(map, server)
        let setting = path + [.key(field.rawValue)]
        let value = field.stored(enabled)
        let token = value ? "true" : "false"
        if let original = table[field.rawValue] {
            guard case .boolean(let old) = original else { throw ConfigIssue(.type) }
            guard old != value else { throw ConfigIssue(.unchanged) }
            guard let entry = tree.entry(setting),
                  let expected = tree.rootValue.replacing(setting, by: .boolean(value))
            else { throw ConfigIssue(.unsupported) }
            return try ChangePreview(self, range: entry.range, replacement: token, expected: expected)
        }

        guard insertIfAbsent else { throw ConfigIssue(.missing) }
        guard let section = tree.headers.first(where: { $0.path == path && !$0.isArrayOfTables })
        else { throw ConfigIssue(.unsupported) }
        var result = table
        result[field.rawValue] = .boolean(value)
        guard let expected = tree.rootValue.replacing(path, by: .table(result)) else { throw ConfigIssue(.unsupported) }
        let offset: Int
        let insertion: String
        switch format {
        case .json, .jsonc:
            let start = section.range.lowerBound
            guard source.indices.contains(start), source[start] == 123 else { throw ConfigIssue(.unsupported) }
            offset = start + 1
            insertion = "\"\(field.rawValue)\": \(token)" + (table.pairs.isEmpty ? "" : ", ")
        case .toml:
            let lineEnd = source[section.range.upperBound...].firstIndex(of: 10)
            offset = lineEnd.map { $0 + 1 } ?? source.count
            let nl = tree.lineBreak
            insertion = (lineEnd == nil ? nl : "") + "\(field.rawValue) = \(token)" + (lineEnd == nil ? "" : nl)
        case .markdown: throw ConfigIssue(.unsupported)
        }
        return try ChangePreview(self, range: offset..<offset, replacement: insertion, expected: expected)
    }

    /// Replace one existing string. Resizing or rewriting a whole array can lose comments.
    public func planArgument(in map: [String], server: String, index: Int,
                             replacingWith text: String) throws(ConfigIssue) -> ChangePreview {
        let (tree, path, _) = try serverInfo(map, server)
        let args = path + [.key("args")]
        guard text.utf8.count <= 4096, !text.utf8.contains(0),
              let entry = tree.entry(args), case .array(let items) = entry.value,
              items.indices.contains(index), entry.position.items.indices.contains(index),
              items.allSatisfy({ if case .text = $0 { return true }; return false }),
              let expected = tree.rootValue.replacing(args + [.index(index)], by: .text(text))
        else { throw ConfigIssue(.unsupported) }
        guard items[index] != .text(text) else { throw ConfigIssue(.unchanged, line: entry.line) }
        let token: String
        if format == .toml {
            token = TOMLFormat.basicString(text)
        } else {
            guard let data = try? JSONEncoder().encode(text) else { throw ConfigIssue(.unsupported) }
            token = String(decoding: data, as: UTF8.self)
        }
        return try ChangePreview(self, range: entry.position.items[index].range, replacement: token, expected: expected)
    }
}
