import Foundation

/// Small, byte-sensitive review for the sample strings. Large changes use a prefix/suffix
/// comparison so adversarial input cannot force an unbounded shortest-edit search.
package struct ReviewLine: Equatable, Sendable {
    package enum Kind: Sendable { case same, minus, plus }
    package let kind: Kind
    package let text: String
}

extension Comparison {
    package var lines: [ReviewLine] {
        func split(_ text: String) -> [Data] {
            if text.isEmpty { return [] }
            var rows: [Data] = []
            let bytes = Data(text.utf8)
            var start = bytes.startIndex
            for i in bytes.indices where bytes[i] == 10 {
                rows.append(bytes.subdata(in: start..<(i + 1)))
                start = i + 1
            }
            if start < bytes.endIndex { rows.append(bytes.subdata(in: start..<bytes.endIndex)) }
            return rows
        }
        let a = split(before), b = split(after)
        let hasCR = before.utf8.contains(13) || after.utf8.contains(13)
        let differentEnd = (before.utf8.last == 10) != (after.utf8.last == 10)
        func line(_ kind: ReviewLine.Kind, _ row: Data) -> ReviewLine {
            let ended = row.last == 10
            let content = ended ? row.dropLast() : row[...]
            var value = String(decoding: content, as: UTF8.self)
            if hasCR { value = value.replacingOccurrences(of: "\r", with: "␍") }
            if differentEnd && !ended { value += "  ⟨no final LF⟩" }
            return ReviewLine(kind: kind, text: value)
        }

        var removed = Set<Int>(), added = Set<Int>()
        if a.count + b.count < 1200 {
            for op in b.difference(from: a) {
                switch op {
                case .remove(let i, _, _): removed.insert(i)
                case .insert(let i, _, _): added.insert(i)
                }
            }
        } else {
            var first = 0, tail = 0
            while first < min(a.count,b.count) && a[first] == b[first] { first += 1 }
            while tail < min(a.count,b.count) - first && a[a.count - 1 - tail] == b[b.count - 1 - tail] { tail += 1 }
            removed = Set(first..<(a.count - tail))
            added = Set(first..<(b.count - tail))
        }
        var i = 0, j = 0, output: [ReviewLine] = []
        while i < a.count || j < b.count {
            if i < a.count && (removed.contains(i) || j == b.count) {
                output.append(line(.minus, a[i]))
                i += 1
            } else if j < b.count && (added.contains(j) || i == a.count) {
                output.append(line(.plus, b[j]))
                j += 1
            } else {
                output.append(line(.same, a[i]))
                i += 1
                j += 1
            }
        }
        return output
    }
}
