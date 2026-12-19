import Foundation
import Testing
@testable import DemoModel

func sample() throws -> Lab {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let registry = try Data(contentsOf: root.appending(path: "../../Registry/tools.v1.json"))
    let samples = try Data(contentsOf: root.appending(path: "Support/Samples.json"))
    return try Lab(registry: registry, examples: samples)
}

@Suite("In-memory preview")
struct WorkflowTests {
    @Test func catalogueUsesLocalDemoFiles() throws {
        let lab = try sample()
        #expect(lab.catalog.count == 8)
        #expect(lab.project.servers.first?.agent.id == "codex")
        #expect(lab.project.servers.first?.agent.config == ".codex/config.toml")
        #expect(Set(lab.project.servers.map(\.agent.id)).count >= 5)
        #expect(lab.project.questions.count == 2)
    }

    @Test(arguments: ["files:codex", "files:antigravity", "docs:gemini-cli", "design:claude-desktop"])
    func toggleIsPreviewedReversibleAndScoped(id: String) throws {
        var lab = try sample()
        let original = lab.project
        let plan = try lab.propose(.toggle(id))
        #expect(plan.comparisons.count == 1)
        #expect(plan.comparisons[0].before != plan.comparisons[0].after)
        #expect(lab.project == original)
        try lab.approve(plan)
        #expect(lab.project.server(id)?.enabled != original.server(id)?.enabled)
        #expect(lab.project.servers.filter { $0.id != id } == original.servers.filter { $0.id != id })
        try lab.approve(lab.propose(.undo))
        #expect(lab.project == original)
        #expect(!lab.canUndo)
    }

    @Test func nativeFlagPolarity() throws {
        let lab = try sample()
        let codex = try lab.propose(.toggle("files:codex")).comparisons[0]
        let google = try lab.propose(.toggle("files:antigravity")).comparisons[0]
        #expect(codex.after.contains("enabled = false"))
        #expect(google.after.contains("\"disabled\": true"))
    }

    @Test func mixedAccountFileIsReadOnly() throws {
        let lab = try sample()
        #expect(throws: PreviewIssue.unsupported) { try lab.propose(.toggle("files:claude-code")) }
    }

    @Test func staleAndRepeatedApprovalsCannotAct() throws {
        var lab = try sample()
        let old = try lab.propose(.toggle("files:codex"))
        let new = try lab.propose(.toggle("docs:gemini-cli"))
        try lab.approve(new)
        #expect(throws: PreviewIssue.stale) { try lab.approve(old) }
        #expect(throws: PreviewIssue.stale) { try lab.approve(new) }
    }

    @Test func projectSwitchInvalidatesReview() throws {
        var lab = try sample()
        let old = try lab.propose(.toggle("files:codex"))
        try lab.selectProject(lab.visibleProjects[1].id)
        #expect(throws: PreviewIssue.stale) { try lab.approve(old) }
        #expect(!lab.canUndo)
    }

    @Test func profilesKeepProjectsAndChoicesSeparate() throws {
        var lab = try sample()
        let original = lab.project
        try lab.approve(lab.propose(.toggle("files:codex")))
        let edited = lab.project
        let plan = try lab.propose(.profile(.personal))
        #expect(lab.profile == .work)
        try lab.approve(plan)
        #expect(lab.profile == .personal)
        #expect(lab.project.id != original.id)
        #expect(lab.project.enabledCount != original.enabledCount)
        #expect(throws: PreviewIssue.missing) { try lab.selectProject(original.id) }
        try lab.approve(lab.propose(.profile(.work)))
        #expect(lab.project == edited)
    }

    @Test func rulesRetainUnicodeAndLineEndings() throws {
        var lab = try sample()
        let original = lab.project.documents[0]
        let changed = "## Résumé\r\nUse Δ and 25 mm.\r\n"
        let review = try lab.propose(.rule(original.id, changed))
        #expect(lab.project.documents[0] == original)
        try lab.approve(review)
        #expect(Array(lab.project.documents[0].body.utf8) == Array(changed.utf8))
        #expect(throws: PreviewIssue.unchanged) { try lab.propose(.rule(original.id, changed)) }
        try lab.approve(lab.propose(.undo))
        #expect(lab.project.documents[0] == original)
    }

    @Test func exportHasPerTargetReviewAndConsent() throws {
        var lab = try sample()
        let original = lab.project
        let ids: Set<String> = ["codex","cursor"]
        let plan = try lab.propose(.export("Use SI units.", ids))
        #expect(plan.comparisons.count == 3) // Two files and the edited master itself.
        #expect(plan.comparisons.map(\.id) == ["codex", "cursor", "master"])
        #expect(plan.consentIDs == ids)
        #expect(plan.comparisons.contains { $0.after.hasPrefix("---\n") })
        #expect(!plan.consentIDs.isEmpty)
        #expect(throws: PreviewIssue.consent) { try lab.approve(plan) }
        try lab.approve(plan, consent: plan.consentIDs)
        #expect(lab.project.documents.filter(\.managed).count == 2)
        try lab.approve(lab.propose(.undo))
        #expect(lab.project == original)
    }

    @Test func queueRequiresReviewAndDoesNotGrantAccess() throws {
        var lab = try sample()
        let q = lab.project.questions[0]
        #expect(throws: PreviewIssue.invalid) { try lab.propose(.answer(q.id, "run")) }
        let plan = try lab.propose(.answer(q.id, q.options[0]))
        #expect(lab.project.questions[0].answer == nil)
        try lab.approve(plan)
        #expect(lab.project.questions[0].answer == q.options[0])
        #expect(throws: PreviewIssue.invalid) { try lab.propose(.answer(q.id, q.options[1])) }
        try lab.approve(lab.propose(.undo))
        #expect(lab.project.questions[0].answer == nil)
    }

    @Test func cloudIsAnIsolatedFixture() throws {
        var lab = try sample()
        let folder = lab.project.folders[0]
        try lab.approve(lab.propose(.link(folder.id)))
        #expect(lab.project.folders[0].linked != folder.linked)
        try lab.approve(lab.propose(.undo))
        #expect(lab.project.folders[0] == folder)
    }

    @Test func emptyAndUnsupportedInputCannotApply() throws {
        let lab = try sample()
        #expect(throws: PreviewIssue.invalid) { try lab.propose(.edit("files:codex", "", [])) }
        #expect(throws: PreviewIssue.invalid) { try lab.propose(.export("x", [])) }
        #expect(throws: PreviewIssue.invalid) { try lab.propose(.export("x", ["unknown"])) }
        #expect(throws: PreviewIssue.missing) { try lab.propose(.toggle("missing")) }
        #expect(throws: PreviewIssue.missing) { try lab.propose(.undo) }
        #expect(throws: (any Error).self) { try Lab(registry: Data(), examples: Data()) }
    }
}
