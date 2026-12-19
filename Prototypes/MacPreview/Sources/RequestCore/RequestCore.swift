import Foundation

// Shared by the Mac launcher and the iOS composer. This target validates
// and formats strings. It cannot open a project, call a provider or send text.
public enum RequestSafety {
    public enum Problem: Error, Equatable { case large, controls, sensitive }

    /// A preflight for text the person deliberately enters. Never log a rejection's input.
    /// Heuristics catch common mistakes and cannot identify every secret.
    public static func check(_ text: String) throws(Problem) {
        guard text.utf8.count <= 32_768 else { throw Problem.large }
        var rows = 1
        for char in text.unicodeScalars {
            switch char.value {
            case 10: rows += 1
            case 9, 13: continue
            case 0...31, 127...159, 0x061C, 0x200B, 0x200E...0x200F, 0x202A...0x202E,
                 0x2060, 0x2066...0x2069, 0xFEFF: throw Problem.controls
            default: break
            }
        }
        guard rows <= 1_500 else { throw Problem.large }
        let privatePattern = #"(?i)(sk-[a-z0-9_-]{10,}|gh[pousr]_[a-z0-9]{10,}|github_pat_[a-z0-9_]{10,}|AKIA[0-9A-Z]{16}|AIza[A-Za-z0-9_-]{25,}|xox[baprs]-[a-z0-9-]{10,}|-----BEGIN [^\n]{0,80}PRIVATE KEY|(?:api[ _-]?key|password|passwd|secret|private[ _-]?key|token|authorization)["']?\s*(?:=|:)\s*\S+|bearer\s+\S{6,}|(?:http|https|ssh|ftp)://[^/\s]{1,512}:[^/\s]{1,512}@|eyJ[a-z0-9_-]{8,}\.[a-z0-9_-]{8,}\.[a-z0-9_-]{8,})"#
        if text.range(of: privatePattern,options: .regularExpression) != nil { throw Problem.sensitive }
        let loginCode = #"(?i)\b(?:(?:log[ -]?in|sign[ -]?in|verification|one[-_ ]?time|recovery)[-_ ]+code|otp)\b["']?[\s:=#-]+(?:is\s+)?["']?\d(?:[ -]?\d){3,}"#
        if text.range(of:loginCode,options:.regularExpression) != nil { throw Problem.sensitive }
        let sensitiveLabel = #"(?i)\b(?:recovery|seed)\s+phrase\s*[:=]|\bmnemonic\s*[:=]|\b(?:0x)?[0-9a-f]{64}\b|\b[5KL][1-9A-HJ-NP-Za-km-z]{50,51}\b"#
        if text.range(of:sensitiveLabel,options:.regularExpression) != nil { throw Problem.sensitive }
        // Flag an isolated group of recovery words. This is a guardrail, not a secret classifier.
        for line in text.split(whereSeparator:\.isNewline) {
            let words = line.split(whereSeparator:\.isWhitespace)
            if [12,15,18,21,24].contains(words.count),
               words.allSatisfy({ (3...8).contains($0.utf8.count) && $0.utf8.allSatisfy { (97...122).contains($0) } }) {
                throw Problem.sensitive
            }
        }
        for component in text.utf8.split(whereSeparator: {
            !(($0 >= 65 && $0 <= 90) || ($0 >= 97 && $0 <= 122) || ($0 >= 48 && $0 <= 57) ||
               $0 == 43 || $0 == 47 || $0 == 95 || $0 == 45)
        }) where component.count >= 36 {
            if Set(component).count >= 18 && component.contains(where: { $0 >= 48 && $0 <= 57 }) {
                throw Problem.sensitive
            }
        }
    }
}

public enum RequestIntent: String, CaseIterable, Identifiable, Sendable {
    case ask = "Ask a question"
    case suggest = "Suggest improvements"
    case change = "Make a change"
    case review = "Review changes"
    public var id: Self { self }
    public var symbol: String {
        switch self {
        case .ask: "bubble.left"
        case .suggest: "lightbulb"
        case .change: "square.and.pencil"
        case .review: "checkmark.rectangle"
        }
    }
    public var prompt: String { text + " Stay in this project. Keep credentials and private data out of the response." }
    public func format(_ detail:String) throws(RequestSafety.Problem) -> String {
        guard detail.count <= 1_000 else { throw .large }
        try RequestSafety.check(detail)
        let trimmed = detail.trimmingCharacters(in:.whitespacesAndNewlines)
        return trimmed.isEmpty ? prompt : trimmed + "\n\n" + prompt
    }
    public var text: String {
        switch self {
        case .ask: "Explain how this project works in plain English. Point me to the relevant files. Leave the files unchanged."
        case .suggest: "Suggest three useful improvements. Explain who each would help, what could go wrong and which files are involved. Leave the files unchanged."
        case .change: "Show me the files you plan to change and wait for my approval. After approval, preserve unrelated work, make the smallest useful edit, run relevant checks and show me the result."
        case .review: "Review the latest changes for bugs and privacy issues. Cite the affected files, rank findings by impact and tell me what still needs testing. Leave the files unchanged."
        }
    }
}
