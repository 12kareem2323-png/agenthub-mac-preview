import Foundation
import ConfCore

public enum ConfigFormat: String, Codable, CaseIterable, Sendable {
    case json, jsonc, toml, markdown
}

/// Parser messages can quote user data. Only a fixed reason and a line number cross this boundary.
public struct ConfigIssue: Error, Equatable, Sendable, LocalizedError, Codable {
    public enum Code: String, Sendable, Codable {
        case syntax, invalidUTF8, duplicate, limit, hiddenKey, unsupported, conflict, missing, type, unchanged
    }

    public let code: Code
    public let line: Int

    init(_ code: Code, line: Int = 1) {
        self.code = code
        self.line = max(1, line)
    }

    public var errorDescription: String? {
        let reason = switch code {
        case .syntax: "Check the file syntax."
        case .invalidUTF8: "Use valid UTF-8 text."
        case .duplicate: "A key appears twice. Resolve the duplicate first."
        case .limit: "This file is too large or too deeply nested."
        case .hiddenKey: "A key contains a hidden character."
        case .unsupported: "This structure is outside the supported format."
        case .conflict: "The input changed. Review a fresh copy."
        case .missing: "The requested setting was not found."
        case .type: "This setting has a different type."
        case .unchanged: "The requested value is already set."
        }
        return "Line \(line). \(reason)"
    }
}

/// In-memory configuration. The application may request the bytes explicitly for a future
/// reviewed operation. The default description and mirror never expand the document.
public struct ConfigDocument: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public static let byteLimit = 1_048_576
    public let format: ConfigFormat
    let snapshotID = UUID()
    let source: Data
    let parsed: ConfDocument?

    public init(_ bytes: Data, format: ConfigFormat) throws(ConfigIssue) {
        guard bytes.count <= Self.byteLimit else { throw ConfigIssue(.limit) }
        let raw = Array(bytes)
        guard String(bytes: raw, encoding: .utf8) != nil else {
            var line = 1
            var start = raw.startIndex
            while start < raw.endIndex {
                let end = raw[start...].firstIndex(of: 10) ?? raw.endIndex
                if String(bytes: raw[start..<end], encoding: .utf8) == nil { break }
                start = end + 1
                line += 1
            }
            throw ConfigIssue(.invalidUTF8, line: line)
        }
        self.source = Data(raw)
        self.format = format
        do {
            switch format {
            case .json, .jsonc: parsed = try JSONReader.parse(raw, strict: format == .json)
            case .toml: parsed = try TOMLReader.parse(raw)
            case .markdown: parsed = nil
            }
        } catch {
            let reason: ConfigIssue.Code = switch error.kind {
            case .syntax: .syntax
            case .duplicate: .duplicate
            case .limit: .limit
            case .hiddenKey: .hiddenKey
            }
            throw ConfigIssue(reason, line: error.line)
        }
        if let parsed {
            guard case .table = parsed.rootValue else { throw ConfigIssue(.unsupported) }
            // Swift String equality normalises Unicode. Never let alternate key spellings
            // resolve to one path when the underlying format treats them as distinct.
            if format == .toml {
                try Self.rejectAmbiguousKeys(parsed.rootValue, in: parsed, path: [])
            }
        }
    }

    private static func rejectAmbiguousKeys(_ value: Value, in doc: ConfDocument, path: ValuePath) throws(ConfigIssue) {
        switch value {
        case .table(let table):
            var keys = Set<String>()
            for pair in table.pairs {
                let next = path + [.key(pair.key)]
                guard keys.insert(pair.key).inserted else {
                    let position = doc.entries.last(where: { $0.path.starts(with: next) })?.line
                        ?? doc.headers.last(where: { $0.path == next })?.line
                    throw ConfigIssue(.duplicate, line: position ?? 1)
                }
                try rejectAmbiguousKeys(pair.value, in: doc, path: next)
            }
        case .array(let items):
            for (index, child) in items.enumerated() {
                try rejectAmbiguousKeys(child, in: doc, path: path + [.index(index)])
            }
        default: break
        }
    }

    public func serialized() -> Data { source }
    public var description: String { "ConfigDocument(\(format.rawValue), contents hidden)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: [:]) }
}
