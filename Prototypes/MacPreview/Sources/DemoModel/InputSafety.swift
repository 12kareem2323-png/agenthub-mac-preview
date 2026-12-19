import Foundation
import RequestCore

extension RequestSafety.Problem {
    var issue:PreviewIssue {
        switch self {
        case .large: .large
        case .sensitive: .sensitive
        case .controls: .controls
        }
    }
}

extension Lab {
    package static func guardExample(_ text:String) throws {
        do { try RequestSafety.check(text) }
        catch { throw error.issue }
    }
}

/// Untrusted pasted instructions are kept separate from the sample projects and never
/// enter the builder's fixed-vocabulary output, the activity history or diagnostics.
package struct TextCheck: Sendable {
    package var earlier = ""
    package var later = ""
    package init() {}
    package var empty: Bool { earlier.isEmpty && later.isEmpty }
    package mutating func swapSides() { (earlier,later) = (later,earlier) }
    package func review() throws -> Comparison {
        try Lab.guardExample(earlier)
        try Lab.guardExample(later)
        guard !earlier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !later.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw PreviewIssue.invalid }
        return Comparison(id:"manual",label:"Your comparison",before:earlier,after:later)
    }
}
