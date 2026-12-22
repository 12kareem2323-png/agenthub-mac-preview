import AppKit
import SwiftUI
import Observation
import DemoModel
import MobileUI

enum Area: String, CaseIterable, Identifiable {
    case projects = "Projects"
    case remote = "Remote access"
    case builder = "Rule builder"
    case compare = "Compare text"
    case servers = "Connections"
    case rules = "Rule files"
    case master = "Master rules"
    case folders = "Cloud folders"
    case phone = "Review examples"
    case activity = "Activity"
    var id: Self { self }
    var icon: String {
        switch self {
        case .projects: "square.grid.2x2"
        case .remote: "laptopcomputer.and.iphone"
        case .builder: "wand.and.stars"
        case .compare: "text.badge.checkmark"
        case .servers: "server.rack"
        case .rules: "doc.text"
        case .master: "square.stack.3d.up"
        case .folders: "cloud"
        case .phone: "checklist"
        case .activity: "clock.arrow.circlepath"
        }
    }
}

enum Dialog: Identifiable {
    case localAI, companion, accounts, handoff(DesktopRequest), credits
    case projectNames(ProjectTransfer)
    case addShortcut, addFolders, editShortcut(ProjectLink), importList, listReview(ShortcutChangeSet)
    case review(Proposal), edit(Server), config(Server), commands, about, reset, guide, profiles, discard(String)
    var id: String {
        switch self {
        case .localAI: "localAI"
        case .projectNames(let source): source.id.uuidString
        case .companion: "mobileCompanion"
        case .accounts: "accounts"
        case .handoff(let ticket): ticket.id.uuidString
        case .credits: "credits"
        case .addShortcut: "addProject"
        case .addFolders: "addFolders"
        case .editShortcut: "editProject"
        case .importList: "reviewImport"
        case .listReview: "changeShortcuts"
        case .review(let plan): plan.id.uuidString
        case .edit(let server): "edit" + server.id
        case .config(let server): "config" + server.id
        case .commands: "commands"
        case .about: "about"
        case .reset: "reset"
        case .guide: "guide"
        case .profiles: "profiles"
        case .discard(let item): "discard." + item
        }
    }
}

enum FilterMode: String, CaseIterable {
    case all = "All states"
    case on = "Enabled"
    case off = "Disabled"
    case risk = "Needs review"
    func includes(_ item: Server) -> Bool {
        switch self {
        case .all: true
        case .on: item.enabled
        case .off: !item.enabled
        case .risk: !item.findings.isEmpty
        }
    }
}

@MainActor @Observable
final class Studio {
    private let pristine: Lab
    var lab: Lab
    var area: Area = .projects
    let launch = Launchpad()
    let gate = DeviceGate()
    let companion = CompanionModel()
    let localAI = LocalWorkspace()
    var starter = StarterSelection()
    var textCheck = TextCheck()
    var comparison: Comparison?
    var inputWarning: String?
    var isUtility: Bool { isLauncher || area == .builder || area == .compare }
    var isLauncher: Bool { area == .projects || area == .remote }
    var focusAgent: String?
    var serverID: String
    var docID: String
    var folderID: String
    var questionID: String
    var historyID: UUID?
    var query = ""
    var filter: FilterMode = .all
    private(set) var editing = EditingSession()
    @ObservationIgnored private var suspendedForm:(Dialog,EditingSession)?
    var sheet: Dialog? {
        didSet {
            if oldValue?.id != sheet?.id {
                if case .localAI = oldValue { localAI.close() }
                editing = EditingSession(sheet)
                if case .localAI = sheet { localAI.open(launch) }
            }
        }
    }
    private var nextDialog: Dialog?
    @ObservationIgnored var pendingOpen:Task<Void,Never>?
    var errorText: String?
    var message: String?
    var showSidebar = true
    var showMarkdown = false
    var deviceIsTablet = false
    var focusTick = 0
    var checked: Set<String> = []
    var drafts: [String: String] = [:]
    var selection: Set<String> = ["codex", "claude-code", "cursor"]
    private var toastTask: Task<Void, Never>?

    init(lab: Lab) {
        self.lab = lab
        pristine = lab
        serverID = lab.project.servers[0].id
        docID = lab.project.documents[0].id
        folderID = lab.project.folders[0].id
        questionID = lab.project.questions[0].id
    }

    var project: Project { lab.project }
    var server: Server { project.server(serverID) ?? project.servers[0] }
    var document: Rule { project.documents.first { $0.id == docID } ?? project.documents[0] }
    var folder: Folder { project.folders.first { $0.id == folderID } ?? project.folders[0] }
    var question: Question { project.questions.first { $0.id == questionID } ?? project.questions[0] }
    var event: Activity? { lab.activity.first { $0.id == historyID } ?? lab.activity.first }
    var agents: [Agent] { lab.catalog.filter { agent in project.servers.contains { $0.agent.id == agent.id } } }

    var results: [Server] {
        let matching = project.servers.filter { s in
            (focusAgent == nil || focusAgent == s.agent.id) && filter.includes(s) &&
            (query.isEmpty || [s.name,s.agent.name,s.transport,s.endpoint].contains { $0.localizedCaseInsensitiveContains(query) })
        }
        var seen: Set<String> = []
        return matching.filter { seen.insert($0.key).inserted }
    }
    var selectedResult: Server? {
        if let row = results.first(where: { $0.key == server.key }) {
            if focusAgent == nil && filter.includes(server) &&
                (query.isEmpty || [server.name,server.agent.name,server.transport,server.endpoint]
                 .contains { $0.localizedCaseInsensitiveContains(query) }) { return server }
            return row
        }
        return results.first
    }
    var draftToken: String { project.id + "/" + docID }
    var ruleDraft: String {
        get { drafts[draftToken] ?? document.body }
        set { drafts[draftToken] = newValue }
    }
    var masterToken: String { project.id + "/master" }
    var masterDraft: String {
        get { drafts[masterToken] ?? project.master }
        set { drafts[masterToken] = newValue }
    }
    func dirty(_ doc: Rule) -> Bool {
        if let text = drafts[project.id + "/" + doc.id] { return !text.utf8.elementsEqual(doc.body.utf8) }
        return false
    }
    func agent(_ id: String) -> String { lab.catalog.first { $0.id == id }?.shortName ?? id }
    func navigate(_ section: Area) {
        inputWarning = nil
        area = section
        if section != .projects { launch.focusDetail = false }
        focusAgent = nil
        query = ""
        filter = .all
        if section == .activity { historyID = lab.activity.first?.id }
        if section == .phone { questionID = (project.questions.first { $0.answer == nil } ?? project.questions[0]).id }
    }
    func showAgent(_ id: String?) {
        navigate(.servers)
        focusAgent = id
        if let result = results.first { serverID = result.id }
    }
    func openServer(_ server: Server) {
        navigate(.servers)
        serverID = server.id
    }
    func switchProject(_ id: String) {
        do {
            try lab.selectProject(id)
            resetSelection()
            announce("Opened \(project.name)")
        } catch { errorText = error.localizedDescription }
    }
    private func resetSelection() {
        serverID = project.servers[0].id
        docID = project.documents[0].id
        folderID = project.folders[0].id
        questionID = project.questions[0].id
        historyID = nil
        selection = ["codex","claude-code","cursor"]
        showMarkdown = false
        navigate(.servers)
    }

    // End the old native sheet first. Replacing a sheet of a different size in place
    // can leave the new controls drawn outside its window on macOS.
    func present(_ next: Dialog) {
        if sheet != nil {
            nextDialog = next
            sheet = nil
        } else { sheet = next }
    }
    func preserveEditingForLock() {
        switch sheet {
        case .addShortcut, .addFolders, .editShortcut, .accounts, .importList:
            guard !launch.busy else { suspendedForm = nil; return }
            if let sheet { suspendedForm = (sheet,editing) }
        default: suspendedForm = nil
        }
    }
    func resumeAfterUnlock() {
        guard let (form,input) = suspendedForm else { return }
        suspendedForm = nil
        guard sheet == nil else { return }
        sheet = form
        editing = input
    }
    func closeForLock() {
        pendingOpen?.cancel()
        launch.invalidateReview()
        nextDialog = nil
        localAI.close()
        sheet = nil
        errorText = nil
        message = nil
        launch.accounts.conceal()
        companion.clearOverlays()
        toastTask?.cancel()
    }
    func sheetEnded() {
        if let next = nextDialog {
            nextDialog = nil
            sheet = next
        }
    }

    func review(_ intent: Intent) {
        do {
            if case .export(_, let targets) = intent,
               project.documents.contains(where: { targets.contains($0.id) && dirty($0) }) {
                errorText = "A selected rule has an unsaved draft. Save or discard that draft in Rule files before exporting."
                return
            }
            let plan = try lab.propose(intent)
            if plan.isUndo && plan.comparisons.contains(where: { change in
                if change.id == "master" { return !masterDraft.utf8.elementsEqual(project.master.utf8) }
                return project.documents.contains(where: { doc in doc.id == change.id && dirty(doc) })
            }) {
                errorText = "A file in this undo has an unsaved draft. Save or discard the draft first."
                return
            }
            present(.review(plan))
        } catch { errorText = error.localizedDescription }
    }

    func apply(_ plan: Proposal, approved: Set<String>) {
        do {
            try lab.approve(plan, consent: approved)
            if plan.isProfile {
                resetSelection()
                announce("\(lab.profile.label) profile active")
            } else {
                for comparison in plan.comparisons {
                    drafts.removeValue(forKey: project.id + "/" + comparison.id)
                    checked.remove(project.id + "/" + comparison.id)
                }
                if area == .activity { historyID = lab.activity.first?.id }
                announce(plan.isUndo ? "Previous version restored" : "Applied to the sample workspace")
            }
            sheet = nil
        } catch { sheet = nil; errorText = error.localizedDescription }
    }
    func compareStarter() {
        if !textCheck.later.isEmpty { sheet = .discard("incoming"); return }
        insertStarter()
    }

    func insertStarter() {
        do {
            textCheck.later = try starter.text()
            comparison = nil
            navigate(.compare)
        } catch { errorText = error.localizedDescription }
    }

    func copyStarter(announceSuccess: Bool = true) {
        do {
            let output = try starter.text()
            #if PREVIEW_QA
            let pasteboard = NSPasteboard(name: .init("local.agenthub.tests.instructions"))
            #else
            let pasteboard = NSPasteboard.general
            #endif
            pasteboard.prepareForNewContents(with: .currentHostOnly)
            guard pasteboard.setString(output, forType: .string) else {
                errorText = "The clipboard was unavailable. Select and copy the preview text manually."
                return
            }
            if announceSuccess { announce("Instructions copied for " + agent(starter.target)) }
        } catch { errorText = error.localizedDescription }
    }

    func reviewEditor() {
        if area == .rules { review(.rule(docID, ruleDraft)) }
        if area == .master { review(.export(masterDraft, selection)) }
    }
    func reset() {
        nextDialog = nil
        lab = pristine
        lab.invalidatePlans()
        textCheck = TextCheck()
        comparison = nil
        drafts.removeAll()
        checked.removeAll()
        deviceIsTablet = false
        starter = StarterSelection()
        launch.clearSampleDrafts()
        showSidebar = true
        sheet = nil
        resetSelection()
        navigate(.builder)
        announce("Restored the original samples")
    }
    func announce(_ hint: String) {
        toastTask?.cancel()
        message = hint
        if gate.phase == .open {
            AccessibilityNotification.Announcement(hint).post()
        }
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            if !Task.isCancelled { self?.message = nil }
        }
    }
}
