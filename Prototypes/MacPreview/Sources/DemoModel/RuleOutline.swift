import Foundation

/// A visible hint for one simple case, never a decision about which instruction wins.
package enum RuleOutline {
    package struct Overlap: Equatable, Sendable {
        package let heading: String
        package let other: String
    }

    private static func sections(_ text: String) -> [(String, String)] {
        var result: [(String, String)] = []
        var heading = ""
        var parts: [String] = []
        var fence: String?
        func record() {
            let content = parts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !heading.isEmpty && !content.isEmpty { result.append((heading, content)) }
        }
        for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let piece = line.trimmingCharacters(in: .whitespaces)
            if piece.hasPrefix("~~~") || piece.hasPrefix("```") {
                if let current = fence {
                    if piece.hasPrefix(current) { fence = nil }
                } else { fence = String(piece.prefix(3)) }
                continue
            }
            if fence != nil { continue }
            let depth = piece.prefix(while: { $0 == "#" }).count
            if (1...6).contains(depth) && piece.dropFirst(depth).first == " " {
                record()
                heading = String(piece.dropFirst(depth + 1)).trimmingCharacters(in: .whitespaces)
                parts = []
            } else { parts.append(piece) }
        }
        record()
        return result
    }

    package static func firstOverlap(draft: String, active: String, documents: [Rule]) -> Overlap? {
        let mine = sections(draft)
        for doc in documents where doc.id != active {
            let others = Dictionary(grouping: sections(doc.body), by: { $0.0.lowercased() })
            for (heading, body) in mine {
                if let match = others[heading.lowercased()], match.contains(where: { $0.1 != body }) {
                    return Overlap(heading: String(heading.prefix(64)), other: doc.name)
                }
            }
        }
        return nil
    }
}
