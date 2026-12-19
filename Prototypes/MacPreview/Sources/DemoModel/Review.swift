import Foundation

package enum Intent: Sendable {
    case toggle(String)
    case edit(String, String, [String])
    case rule(String, String)
    case export(String, Set<String>)
    case profile(Profile)
    case link(String)
    case answer(String, String)
    case undo
}

package struct Comparison: Identifiable, Equatable, Sendable {
    package let id: String
    package let label: String
    package let before: String
    package let after: String
    package var confirm = false

    package func reversed() -> Comparison {
        Comparison(id: id, label: label, before: after, after: before)
    }
}

package struct Proposal: Identifiable, Sendable {
    package let id = UUID()
    package let title: String
    package let explanation: String
    package let symbol: String
    package let comparisons: [Comparison]
    package var consentIDs: Set<String> { Set(comparisons.filter(\.confirm).map(\.id)) }
    package var isUndo: Bool { direction == .undo }
    package var isProfile: Bool { direction == .profile }
    fileprivate let base: UUID
    fileprivate let result: Project
    fileprivate let direction: Direction
    fileprivate enum Direction { case forward, undo, profile }
}

package struct Activity: Identifiable, Sendable {
    package let id: UUID
    package let title: String
    package let date: Date
    package let symbol: String
    package let projectID: String
    package let comparisons: [Comparison]
    package let isUndo: Bool
}

private struct Revision: Sendable {
    let event: Activity
    let prior: Project
}

/// An isolated exercise for the interaction design. There is intentionally no persistence.
package struct Lab: Sendable {
    package let catalog: [Agent]
    private var projects: [Project]
    private var selected: Int
    private var token = UUID()
    private var revisions: [String: [Revision]] = [:]
    private var events: [Activity] = []
    package var project: Project { projects[selected] }
    package var profile: Profile { project.profile }
    package var visibleProjects: [Project] { projects.filter { $0.profile == profile } }
    package var activity: [Activity] { events.filter { $0.projectID == project.id }.reversed() }
    package var undoID: UUID? { revisions[project.id]?.last?.event.id }
    package var canUndo: Bool { undoID != nil }

    package init(registry: Data, examples: Data) throws {
        let initial = try Fixtures(registry: registry, examples: examples)
        catalog = initial.catalog
        projects = initial.projects
        guard let first = projects.firstIndex(where: { $0.profile == .work }) else {
            throw PreviewIssue.damaged
        }
        selected = first
    }

    package mutating func invalidatePlans() { token = UUID() }

    package mutating func selectProject(_ id: String) throws {
        guard let next = projects.firstIndex(where: { $0.id == id && $0.profile == profile }) else {
            throw PreviewIssue.missing
        }
        guard next != selected else { return }
        selected = next
        token = UUID()
    }

    package func propose(_ intent: Intent) throws -> Proposal {
        var next = project
        var changes: [Comparison] = []
        var title: String
        var note: String
        var icon: String
        var direction: Proposal.Direction = .forward

        switch intent {
        case .toggle(let id):
            guard let i = next.servers.firstIndex(where: { $0.id == id }) else { throw PreviewIssue.missing }
            let old = next.servers[i]
            guard old.agent.canToggle else { throw PreviewIssue.unsupported }
            next.servers[i].enabled.toggle()
            title = "Turn \(old.name) \(old.enabled ? "off" : "on")"
            icon = "power"
            note = "This affects only \(old.agent.name) in \(project.name). Other agents keep their settings." + (old.enabled ? "" : (old.findings.first.map { " " + $0 } ?? ""))
            changes = [Comparison(id: id, label: old.agent.stateFile ?? old.agent.config,
                                  before: old.stateExcerpt, after: next.servers[i].stateExcerpt)]
        case .edit(let id, let entered, let args):
            guard let i = next.servers.firstIndex(where: { $0.id == id }) else { throw PreviewIssue.missing }
            let old = next.servers[i]
            guard old.agent.canToggle, old.enabled else { throw PreviewIssue.unsupported }
            let endpoint = entered.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !endpoint.isEmpty, endpoint.utf8.count <= 256,
                  !endpoint.contains(where: { $0.isWhitespace || $0.isNewline }),
                  args.count <= 32, args.allSatisfy({ !$0.isEmpty && $0.utf8.count <= 512 && !$0.contains(where: \.isNewline) }) else {
                throw PreviewIssue.invalid
            }
            if old.remote {
                guard args.isEmpty, let url = URLComponents(string: endpoint),
                      ["http","https"].contains(url.scheme), url.host?.isEmpty == false, !endpoint.contains("\\"),
                      url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else {
                    throw PreviewIssue.invalid
                }
            } else if endpoint.contains("://") { throw PreviewIssue.invalid }
            try Self.guardExample(([endpoint] + args).joined(separator: " "))
            next.servers[i].endpoint = endpoint
            next.servers[i].args = args
            let server = next.servers[i]
            title = "Edit \(server.name)"
            note = "\(server.agent.name) · " + (server.findings.first ?? "The command and address are never used.")
            icon = "slider.horizontal.3"
            changes = [Comparison(id: id, label: old.agent.config, before: old.configExcerpt, after: server.configExcerpt)]
        case .rule(let id, let draft):
            guard let i = next.documents.firstIndex(where: { $0.id == id }) else { throw PreviewIssue.missing }
            guard !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw PreviewIssue.invalid }
            try Self.guardExample(draft)
            let doc = next.documents[i]
            title = "Save \(doc.name)"
            note = "Review the draft in \(project.name). " +
                (doc.agents.count > 1 ? "Several agents may read this file." : doc.label + ".")
            icon = "doc.text"
            changes = [Comparison(id: id, label: doc.path, before: doc.body, after: draft)]
            next.documents[i].body = draft
            // Editing a generated file makes the next export ask again.
            next.documents[i].managed = false
        case .export(let source, let ids):
            guard !ids.isEmpty, !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  ids.isSubset(of: Set(next.documents.map(\.id))) else { throw PreviewIssue.invalid }
            try Self.guardExample(source)
            let header = "<!-- Managed by AgentHub Preview. Edit the master to update. -->\n\n"
            for i in next.documents.indices where ids.contains(next.documents[i].id) {
                let doc = next.documents[i]
                let frontMatter = doc.id == "cursor" ? "---\ndescription: Project style\nalwaysApply: true\n---\n\n" : ""
                let body = frontMatter + header + source
                try Self.guardExample(body)
                guard !body.utf8.elementsEqual(doc.body.utf8) else { continue }
                changes.append(Comparison(id: doc.id, label: doc.path, before: doc.body, after: body, confirm: !doc.managed))
                next.documents[i].body = body
                next.documents[i].managed = true
            }
            if !source.utf8.elementsEqual(next.master.utf8) {
                changes.append(Comparison(id: "master", label: "Master rules", before: next.master, after: source))
                next.master = source
            }
            let count = changes.filter { $0.id != "master" }.count
            title = count == 0 ? "Save master rules" : "Export to \(count) \(count == 1 ? "file" : "files")"
            note = "Check each copy for \(project.name). Approve replacing each existing sample file separately."
            icon = "square.and.arrow.up"
        case .link(let id):
            guard let i = next.folders.firstIndex(where: { $0.id == id }) else { throw PreviewIssue.missing }
            let folder = next.folders[i]
            next.folders[i].linked.toggle()
            title = (folder.linked ? "Unlink " : "Link ") + folder.title
            icon = "cloud"
            note = "Only this example folder changes. No account is contacted and no files are downloaded."
            let label = folder.title + " / " + folder.label
            changes = [Comparison(id: id, label: label, before: folder.linked ? "Linked" : "Unlinked",
                                  after: folder.linked ? "Unlinked" : "Linked")]
        case .answer(let id, let choice):
            guard let i = next.questions.firstIndex(where: { $0.id == id }) else { throw PreviewIssue.missing }
            let q = next.questions[i]
            guard q.answer == nil, q.options.contains(choice) else { throw PreviewIssue.invalid }
            next.questions[i].answer = choice
            title = "Confirm \(q.title.lowercased())"
            icon = "iphone"
            note = "Simulated reply for \(q.agent). It cannot approve a command or contact another device."
            changes = [Comparison(id: id, label: q.prompt, before: "Waiting for a reply", after: choice)]
        case .profile(let target):
            guard target != profile else { throw PreviewIssue.unchanged }
            guard let destination = projects.first(where: { $0.profile == target }) else { throw PreviewIssue.missing }
            func details(_ item: Project) -> String {
                let names = projects.filter { $0.profile == item.profile }.map(\.name).joined(separator: ", ")
                return "\(item.profile.label) profile\n\(names)\n\(item.enabledCount) enabled definitions in \(item.name)\n" +
                    item.folders.filter(\.linked).map(\.title).joined(separator: ", ")
            }
            changes = [Comparison(id: "profile", label: "Active workspace", before: details(project), after: details(destination))]
            next = destination
            title = "Switch to \(target.label)"
            icon = target.symbol
            note = "Only the visible sample projects change. Your accounts and login details stay untouched."
            direction = .profile
        case .undo:
            guard let previous = revisions[project.id]?.last else { throw PreviewIssue.missing }
            title = "Undo “\(previous.event.title)”"
            icon = "arrow.uturn.backward"
            note = "This restores the previous sample version of \(project.name)."
            changes = previous.event.comparisons.map { $0.reversed() }
            next = previous.prior
            direction = .undo
        }
        guard changes.contains(where: { !$0.before.utf8.elementsEqual($0.after.utf8) }) else {
            throw PreviewIssue.unchanged
        }
        return Proposal(title: title, explanation: note, symbol: icon, comparisons: changes,
                        base: token, result: next, direction: direction)
    }

    package mutating func approve(_ plan: Proposal, consent: Set<String> = []) throws {
        guard plan.base == token else { throw PreviewIssue.stale }
        guard plan.consentIDs.isSubset(of: consent) else { throw PreviewIssue.consent }
        if plan.direction == .profile {
            guard let index = projects.firstIndex(where: { $0.id == plan.result.id }) else { throw PreviewIssue.missing }
            selected = index
            token = UUID()
            return
        }
        let prior = project
        let event = Activity(id: plan.id, title: plan.title, date: Date(), symbol: plan.symbol,
                             projectID: prior.id, comparisons: plan.comparisons, isUndo: plan.isUndo)
        if plan.isUndo {
            _ = revisions[prior.id]?.popLast()
        } else {
            revisions[prior.id, default: []].append(Revision(event: event, prior: prior))
            if (revisions[prior.id]?.count ?? 0) > 50 { revisions[prior.id]?.removeFirst() }
        }
        events.append(event)
        if events.count > 240 { events.removeFirst() }
        projects[selected] = plan.result
        token = UUID()
    }

}
