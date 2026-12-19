import AppKit
import Foundation
import DemoModel
import Security
import IOKit.pwr_mgt
import Observation

enum CodexBridge {
    static let bundle = "com.openai.codex"

    /// Pin the expected signing team as well as the bundle identifier.
    /// No generic URL dispatch, default browser, script, command or SSH fallback.
    nonisolated static func verified(_ url: URL) -> Bool {
        let expected = #"anchor apple generic and identifier "com.openai.codex" and certificate leaf[subject.OU] = "2DC432GLL2""#
        var requirement: SecRequirement?
        var code: SecStaticCode?
        let ordinary = SecCSFlags(rawValue:0)
        guard url.isFileURL, url.pathExtension == "app",
              SecRequirementCreateWithString(expected as CFString,ordinary,&requirement) == errSecSuccess,
              let requirement, SecStaticCodeCreateWithPath(url as CFURL,ordinary,&code) == errSecSuccess,
              let code else { return false }
        let checks = SecCSFlags(rawValue:kSecCSCheckAllArchitectures | kSecCSStrictValidate)
        return SecStaticCodeCheckValidity(code,checks,requirement) == errSecSuccess
    }
    @MainActor static func destination() async -> URL? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:bundle) else { return nil }
        let valid = await Task.detached(priority: .userInitiated) { verified(url) }.value
        return valid ? url : nil
    }
    @MainActor static func launch(_ target:CodexTarget,authorize:() -> Bool) async throws {
        let link = try target.address()
        guard let appURL = await destination() else { throw ShortcutProblem.unavailable }
        try Task.checkCancellation()
        guard authorize() else { throw CancellationError() }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.createsNewApplicationInstance = false
        let opened = try await NSWorkspace.shared.open([link],withApplicationAt:appURL,configuration:configuration)
        guard opened.bundleIdentifier == bundle else { throw ShortcutProblem.unavailable }
    }
}

@MainActor @Observable final class AwakeTimer {
    private(set) var end: Date?
    private(set) var identifier: IOPMAssertionID?
    private var expiry: Task<Void,Never>?
    private(set) var error: String?
    var selected = 60
    var active: Bool { identifier != nil }
    var presentInSystem: Bool {
        guard let identifier else { return false }
        return IOPMAssertionCopyProperties(identifier)?.takeRetainedValue() != nil
    }
    func start() { begin(seconds:TimeInterval(min(max(30,selected),240) * 60)) }
    #if PREVIEW_QA
    func shortCheck() { begin(seconds:3) }
    #endif
    private func begin(seconds: TimeInterval) {
        guard !active else { return }
        var id: IOPMAssertionID = 0
        let status = IOPMAssertionCreateWithDescription(
            "PreventUserIdleSystemSleep" as CFString, "AgentHub temporary project session" as CFString,
            nil, nil, nil, seconds, "TimeoutActionRelease" as CFString, &id)
        guard status == kIOReturnSuccess else {
            error = "macOS couldn’t start the timer. You can use Keep this Mac awake in ChatGPT’s Connections settings."
            return
        }
        identifier = id
        error = nil
        end = Date().addingTimeInterval(seconds)
        expiry = Task { [weak self] in
            try? await Task.sleep(for:.seconds(seconds))
            if !Task.isCancelled { self?.stop() }
        }
    }
    func stop() {
        expiry?.cancel()
        expiry = nil
        if let identifier { _ = IOPMAssertionRelease(identifier) }
        identifier = nil
        end = nil
    }
}

@MainActor @Observable final class Launchpad {
    #if PREVIEW_QA
    let vault = ShortcutVault.isolatedQA
    #else
    let vault = ShortcutVault()
    #endif
    let accounts = WorkspaceAccounts()
    var snapshot = ShortcutSnapshot.empty
    var focusDetail = false
    var draftsOnly = false
    var currentProfile:UUID? { usingExamples ? nil : accounts.book.active(selected) }
    func profileName(for project:ProjectLink?) -> String {
        accounts.name(accounts.book.active(project))
    }
    var currentCaption:String { usingExamples ? "Sample projects" : profileName(for:selected) }
    var draftCount:Int { entries.filter { !details(for:$0).isEmpty }.count }
    var offered: [ProjectLink] = []
    var selection:String? { didSet { if selection != oldValue { invalidateReview() } } }
    private(set) var draftRevision:UInt64 = 0
    func invalidateReview() { draftRevision &+= 1 }
    var filter = ""
    var scope = ProjectSource.all
    private struct WorkingDraft {
        var task = ProjectTask.ask
        var detail = ""
        var previous:(text:String, ai:Bool)?
        var ai = false
        var pasteTooLong = false
    }
    // Drafts never join the shortcut ledger. A different path or thread gets a fresh draft.
    private struct Destination:Hashable {
        var item:ProjectLink
        let profile:UUID?
    }
    private func key(for item:ProjectLink) -> Destination {
        Destination(item:item,profile:accounts.book.active(item))
    }
    private var personalDrafts: [Destination:WorkingDraft] = [:]
    func forgetDrafts(for ids:Set<UUID>) {
        // Every account edit, including selecting a different label, ends the review.
        invalidateReview()
        personalDrafts = personalDrafts.filter { row in row.key.profile.map { !ids.contains($0) } ?? true }
        if visible.isEmpty { draftsOnly = false }
    }
    private var sampleDrafts: [ProjectLink:WorkingDraft] = [:]
    var task: ProjectTask {
        get {
            guard let key = selected else { return .ask }
            return (usingExamples ? sampleDrafts[key] : personalDrafts[self.key(for:key)])?.task ?? .ask
        }
        set {
            guard let key = selected else { return }
            var draft = working(key)
            guard draft.task != newValue else { return }
            draft.task = newValue
            saveDraft(draft,for:key)
        }
    }
    func task(for item:ProjectLink) -> ProjectTask {
        (usingExamples ? sampleDrafts[item] : personalDrafts[key(for:item)])?.task ?? .ask
    }
    func details(for item:ProjectLink) -> String {
        (usingExamples ? sampleDrafts[item] : personalDrafts[key(for:item)])?.detail ?? ""
    }
    func updateDetails(_ text:String, for item:ProjectLink) {
        guard item == selected else { return }
        var draft = working(item)
        guard text.utf8.count <= 8192 else {
            draft.pasteTooLong = true
            saveDraft(draft,for:item)
            return
        }
        draft.pasteTooLong = false
        if text != draft.detail {
            draft.previous = nil
            if text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { draft.ai = false }
        }
        draft.detail = text
        saveDraft(draft,for:item)
    }
    private func working(_ item:ProjectLink) -> WorkingDraft {
        (usingExamples ? sampleDrafts[item] : personalDrafts[key(for:item)]) ?? .init()
    }
    private func saveDraft(_ draft:WorkingDraft,for item:ProjectLink) {
        // Clearing the last character must not silently move the editor to the
        // next project in the filtered list while the user is still typing.
        if draftsOnly && draft.detail.isEmpty && selected == item {
            selection = item.id
            draftsOnly = false
        }
        invalidateReview()
        if usingExamples { sampleDrafts[item] = draft }
        else { personalDrafts[key(for:item)] = draft }
    }
    func pasteRejected(_ item:ProjectLink) -> Bool { working(item).pasteTooLong }
    func canUndoSuggestion(_ item:ProjectLink) -> Bool { working(item).previous != nil }
    func assisted(_ item:ProjectLink) -> Bool { working(item).ai }
    func applySuggestion(_ text:String,to item:ProjectLink,ai:Bool) {
        guard item == selected, (try? task(for:item).composed(text)) != nil else { return }
        var draft = working(item)
        draft.previous = (draft.detail,draft.ai)
        draft.detail = text
        draft.ai = ai || draft.ai
        draft.pasteTooLong = false
        saveDraft(draft,for:item)
    }
    func undoSuggestion(_ item:ProjectLink) {
        guard item == selected, let value = working(item).previous else { return }
        var draft = working(item)
        draft.detail = value.text
        draft.previous = nil
        draft.ai = value.ai
        draft.pasteTooLong = false
        saveDraft(draft,for:item)
    }
    func clearSampleDrafts() { invalidateReview(); sampleDrafts.removeAll() }
    func afterApproval(_ plan:ShortcutChangeSet) {
        invalidateReview()
        // A rename preserves a draft only when both destinations are exactly the same.
        if plan.isEdit, let old=plan.removals.first, let new=plan.additions.first,
           old.folder == new.folder, old.thread == new.thread {
            for (destination,draft) in personalDrafts where destination.item == old {
                personalDrafts[Destination(item:new,profile:destination.profile)] = draft
            }
        }
        personalDrafts = personalDrafts.filter { plan.after.contains($0.key.item) }
        offered.removeAll { row in plan.after.contains(where:{ $0.id == row.id }) }
        selection = plan.additions.first?.id ?? plan.after.first?.id
        resetFilters()
    }
    func resetFilters() { filter = ""; scope = .all; draftsOnly = false; focusDetail = false }

    var loading = true
    var busy = false
    var warning: String?
    var importFailed = false
    var usingExamples = false { didSet { if oldValue != usingExamples { invalidateReview() } } }
    let timer = AwakeTimer()
    static let examples: [ProjectLink] = [
        "Wallet Studio","Atlas Studio","Beacon API","Daily Notes","Orbit Design","Tempo","Studio Calendar",
        "Field Guide","Lab Monitor","Parcel","Canvas Web","Archive"
    ].compactMap { try? ProjectLink(label:$0,folder:"/Users/example/Projects/" + $0) }
    var entries: [ProjectLink] { usingExamples ? Self.examples : snapshot.entries }
    var visible: [ProjectLink] {
        entries.filter { item in
            (!draftsOnly || !details(for:item).isEmpty) &&
            (scope.matches(item,query:filter) ||
             (!usingExamples && !filter.isEmpty && scope.matches(item,query:"") && profileName(for:item).localizedStandardContains(filter)))
        }
    }
    var selected: ProjectLink? { visible.first { $0.id == selection } ?? visible.first }
    func neighbour(_ offset:Int) -> ProjectLink? {
        let projects = visible
        guard let selected, let index = projects.firstIndex(of:selected),
              offset == -1 || offset == 1, projects.indices.contains(index + offset) else { return nil }
        return projects[index + offset]
    }
    func moveSelection(_ offset:Int) {
        if let next = neighbour(offset) { selection = next.id }
    }
    var maySave: Bool { !busy && !loading && warning == nil }

    func start(importing: Bool) async {
        defer { loading = false }
        await accounts.load()
        do {
            snapshot = try await vault.snapshot()
        } catch {
            warning = (error as? ShortcutProblem)?.localizedDescription ?? ShortcutProblem.malformed.localizedDescription
            return
        }
        do {
            if importing {
                let candidates = try await Task.detached(priority:.utility) {
                    try Self.receive()
                }.value
                offered = candidates.filter { row in !snapshot.entries.contains(where:{ $0.id == row.id }) }
            }
        } catch {
            importFailed = true
        }
    }
    // A one-time, explicit onboarding input. It never names or opens an external file.
    private nonisolated static func receive() throws -> [ProjectLink] {
        let input = FileHandle.standardInput
        var raw = Data()
        let limit = 65_536
        var st = stat()
        guard fstat(input.fileDescriptor,&st) == 0, st.st_mode & S_IFMT == S_IFIFO else {
            throw ShortcutProblem.malformed
        }
        let deadline = ProcessInfo.processInfo.systemUptime + 3
        while raw.count <= limit {
            var p = pollfd(fd:input.fileDescriptor,events:Int16(POLLIN),revents:0)
            guard ProcessInfo.processInfo.systemUptime < deadline, poll(&p,1,1500)>0 else {
                throw ShortcutProblem.malformed
            }
            guard let bytes = try input.read(upToCount: min(4096,limit+1-raw.count)), !bytes.isEmpty else { break }
            raw += bytes
        }
        return try ProjectLink.candidates(raw)
    }
}

/// Only a still-current sheet may confirm this one request. The desktop
/// destination is rechecked after asynchronous application verification.
struct DesktopRequest:Identifiable,Equatable {
    let id = UUID()
    let target:CodexTarget
    let item:ProjectLink
    let account:UUID?
    let revision:UInt64
    let copy:Bool

    @MainActor func matches(_ launch:Launchpad) -> Bool {
        guard !launch.usingExamples, launch.snapshot.entries.contains(item),
              launch.selected == item, launch.currentProfile == account,
              launch.draftRevision == revision else { return false }
        if copy {
            guard !launch.pasteRejected(item),
                  (try? launch.task.composed(launch.details(for:item))) != nil else { return false }
        }
        switch target {
        case .connections: return false
        case .existing(let id): return item.thread == id
        case .draft(let destination,let task):
            guard destination == item, item.folder != nil else { return false }
            if copy { return task == nil }
            return !launch.pasteRejected(item) && task == launch.task
        }
    }
}

extension Studio {
    func applyList(_ plan: ShortcutChangeSet, imported: Bool) {
        guard launch.maySave, !launch.usingExamples else { return }
        launch.busy = true
        Task {
            defer { launch.busy = false }
            do {
                launch.snapshot = try await launch.vault.approve(plan)
                if imported { launch.offered.removeAll() }
                launch.afterApproval(plan)
                sheet = nil
                announce(plan.isUndo ? "Previous shortcut list restored" : "Saved shortcuts on this Mac")
            } catch {
                sheet = nil
                errorText = (error as? ShortcutProblem)?.localizedDescription ?? ShortcutProblem.saving.localizedDescription
            }
        }
    }
    func addProject() {
        guard launch.maySave else { return }
        launch.usingExamples = false
        launch.resetFilters()
        navigate(.projects)
        present(.addShortcut)
    }
    @discardableResult func copyRequest(for item:ProjectLink) -> Bool {
        guard launch.selected == item, !launch.pasteRejected(item) else { return false }
        do {
            let request = try launch.task.composed(launch.details(for:item))
            #if PREVIEW_QA
            let board = NSPasteboard(name:.init("local.agenthub.tests.request"))
            #else
            let board = NSPasteboard.general
            #endif
            board.prepareForNewContents(with:.currentHostOnly)
            guard board.setString(request,forType:.string) else {
                errorText = "The clipboard is unavailable. Select the draft and copy it manually."
                return false
            }
            announce("Request copied on this Mac")
            return true
        } catch { errorText = error.localizedDescription; return false }
    }
    func openCodex(_ action:CodexTarget,copy:Bool = false) {
        guard !launch.busy, !launch.accounts.working else { return }
        if action == .connections {
            guard !copy else { return }
            dispatchToCodex(action,request:nil)
            return
        }
        guard let item = launch.selected else { return }
        let request = DesktopRequest(target:action,item:item,account:launch.currentProfile,
                                     revision:launch.draftRevision,copy:copy)
        guard request.matches(launch) else { return }
        if copy || !launch.accounts.book.items.isEmpty {
            present(.handoff(request))
        } else {
            dispatchToCodex(action,request:request)
        }
    }

    func canAccept(_ ticket:DesktopRequest) -> Bool {
        guard case .handoff(let presented) = sheet, presented.id == ticket.id,
              !launch.busy, !launch.accounts.working else { return false }
        return presented == ticket && ticket.matches(launch)
    }

    func acceptHandoff(_ ticket:DesktopRequest) {
        guard gate.phase == .open, canAccept(ticket) else { return }
        sheet = nil
        dispatchToCodex(ticket.target,request:ticket)
    }

    private func dispatchToCodex(_ action:CodexTarget,request:DesktopRequest?) {
        guard gate.phase == .open, pendingOpen == nil else { return }
        launch.busy = true
        pendingOpen = Task { @MainActor in
            defer { launch.busy = false; pendingOpen = nil }
            do {
                try Task.checkCancellation()
                try await CodexBridge.launch(action) {
                    guard self.gate.phase == .open, !Task.isCancelled else { return false }
                    guard let request else { return action == .connections }
                    guard !self.launch.accounts.working, request.matches(self.launch) else { return false }
                    return !request.copy || self.copyRequest(for:request.item)
                }
            } catch is CancellationError {
                // A lock or a change during app verification closes this request.
            } catch {
                if !Task.isCancelled && gate.phase == .open {
                    errorText = ShortcutProblem.unavailable.localizedDescription
                }
            }
        }
    }
}
