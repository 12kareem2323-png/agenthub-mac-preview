import Foundation

/// Builds paste-ready instructions from a fixed vocabulary. No arbitrary text, project data,
/// environment values or user filenames are accepted by this output path.
package enum Starter: String, CaseIterable, Identifiable, Sendable {
    case everyday, code, research, review
    package var id: String { rawValue }
    package var title: String {
        switch self {
        case .everyday: "Everyday work"
        case .code: "Build a feature"
        case .research: "Research a topic"
        case .review: "Review changes"
        }
    }
    package var detail: String {
        switch self {
        case .everyday: "Keep files organised"
        case .code: "Make focused edits"
        case .research: "Check facts and sources"
        case .review: "Find issues before sharing"
        }
    }
    package var symbol: String {
        switch self {
        case .everyday: "folder.fill"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .research: "book.closed.fill"
        case .review: "checklist"
        }
    }
    package var tone: String {
        switch self {
        case .everyday: "ocean"
        case .code: "violet"
        case .research: "amber"
        case .review: "jade"
        }
    }
    package var core: [String] {
        switch self {
        case .everyday: [
            "Keep new work in the project folder and give each file a clear name.",
            "Keep source material separate from drafts and finished work."
        ]
        case .code: [
            "Read the relevant code and existing tests before making changes.",
            "Follow the conventions in this project and keep unrelated code intact.",
            "Run the relevant tests and include the results in your handover."
        ]
        case .research: [
            "Use primary sources for important claims and link to the exact pages.",
            "Separate confirmed facts from assumptions and flag conflicting evidence.",
            "Say when a reference is missing. Never invent a source or measurement."
        ]
        case .review: [
            "Read the change and explain how it affects the person using the product.",
            "List issues in order of impact. Include the file, line and how to reproduce each one.",
            "Leave the files untouched unless I ask for a fix."
        ]
        }
    }

    package func instructions(for target: String, including options: Set<Guardrail>) throws -> String {
        guard StarterSelection.targets.contains(target) else { throw PreviewIssue.invalid }
        let header = target == "cursor" ? "---\ndescription: Project instructions\nalwaysApply: true\n---\n\n" : ""
        let extras = Guardrail.allCases.filter { options.contains($0) }.map(\.body)
        let text = header + "# Project instructions\n\n" + (core + extras).map { "- " + $0 }.joined(separator: "\n") + "\n"
        try Lab.guardExample(text)
        return text
    }
}

package enum Guardrail: String, CaseIterable, Identifiable, Sendable {
    case originals, secrets, verify, plain, decisions
    package var id: String { rawValue }
    package static let defaults: Set<Guardrail> = [.originals,.secrets,.verify]
    package var title: String {
        switch self {
        case .originals: "Protect original files"
        case .secrets: "Keep credentials private"
        case .verify: "Verify the result"
        case .plain: "Use plain English"
        case .decisions: "Explain trade-offs"
        }
    }
    package var body: String {
        switch self {
        case .originals: "Ask before deleting a file or replacing an original."
        case .secrets: "Keep passwords, tokens and private keys out of code, logs and replies."
        case .verify: "Check the finished work and say exactly what you could and could not verify."
        case .plain: "Use plain English and explain technical terms the first time you use them."
        case .decisions: "Explain important choices and their trade-offs before changing the plan."
        }
    }
}

package struct StarterSelection: Equatable, Sendable {
    package static let targets = ["codex","claude-code","claude-desktop","gemini-cli","antigravity","cursor"]
    package var task = Starter.everyday
    package var target = "codex"
    package var options = Guardrail.defaults
    package init() {}
    package func text() throws -> String { try task.instructions(for: target, including: options) }
}
