import SwiftUI
import AppKit
import DemoModel
import LocalCompute

@MainActor @Observable final class LocalWorkspace {
    enum Mode:String,CaseIterable,Identifiable {
        case local = "Local task", limit = "Codex limit"
        var id:Self { self }
    }
    enum Prompt:Identifiable,Equatable {
        case download(ModelProfile), file(ModelProfile,URL), remove(ModelProfile)
        var id:String { model.id + (isRemoval ? "-remove" : isFile ? "-file" : "-download") }
        var model:ModelProfile {
            switch self { case .download(let p), .file(let p,_), .remove(let p): p }
        }
        var isRemoval:Bool { if case .remove = self { return true }; return false }
        var isFile:Bool { if case .file = self { return true }; return false }
    }

    private(set) var resources = MacResources.current()
    private(set) var installed = Set<String>()
    private(set) var available = Set<String>()
    private(set) var selected = ModelProfile.catalogue[0]
    var suggested:ModelProfile? { resources.recommendation(installed:installed) }
    var mode = Mode.local { didSet { clearResult() } }
    var job = TextJob.summary { didSet { clearResult() } }
    var permission = false { didSet { if !permission { cancel() }; clearResult() } }
    private(set) var showingExample = false
    private var otherNote:String?
    var input = "" { didSet { if input != oldValue { clearResult() } } }
    var prompt:Prompt?
    var notice:String?
    var issue:String?
    var detailOpen = false
    private(set) var result:Suggestion?
    private(set) var tidy:String?
    private(set) var progress:LocalStage?
    private(set) var visit = UUID()
    private(set) var context:LocalContext?
    private(set) var item:ProjectLink?
    private(set) var projectCaption = ""
    private(set) var accountCaption = ""
    private var jobID:UUID?
    private var inventoryRequest:UUID?
    private var fresh = true
    @ObservationIgnored private var work:Task<Void,Never>?
    @ObservationIgnored private weak var panel:NSOpenPanel?

    var busy:Bool { jobID != nil }
    var canRun:Bool {
        NativeModel.available && permission && hasCopy && !busy && prompt == nil && !oversized &&
        !input.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && resources.runBlock(selected) == nil
    }
    var hasCopy:Bool { installed.contains(selected.id) }
    var hasFile:Bool { available.contains(selected.id) }
    var oversized:Bool { input.count > 1200 || input.utf8.count > 3000 }
    var preview:String? { result?.text ?? tidy }
    var source:String? { result?.label ?? (tidy == nil ? nil : "Whitespace tidy · Local rules · No AI") }

    func open(_ launch:Launchpad) {
        close()
        fresh = true
        mode = .local
        job = .summary
        item = launch.selected
        projectCaption = item?.label ?? "Scratchpad"
        accountCaption = launch.currentCaption
        context = binding(launch)
        input = context?.draft ?? ""
        issue = nil
        notice = nil
        detailOpen = false
        refresh()
    }

    func refresh() {
        resources = .current()
        let id = UUID()
        inventoryRequest = id
        Task {
            let state = await LocalService.shared.inventory()
            guard id == inventoryRequest else { return }
            installed = state.installed
            available = state.existing
            if fresh {
                let ready = ModelProfile.catalogue.filter { installed.contains($0.id) && resources.runBlock($0) == nil }
                if let recommended = suggested, ready.contains(recommended) {
                    selected = recommended
                } else if let choice = ready.first ?? ModelProfile.catalogue.first(where:{installed.contains($0.id)}) ?? suggested {
                    selected = choice
                } else { selected = ModelProfile.catalogue[0] }
                fresh = false
            }
        }
    }

    private func binding(_ launch:Launchpad) -> LocalContext {
        let project = launch.selected
        return LocalContext(project:project?.id ?? "",account:launch.usingExamples ? "example" : launch.currentProfile?.uuidString ?? "none",
                            draft:project.map { launch.details(for:$0) } ?? "",visit:visit,revision:launch.draftRevision)
    }
    func matches(_ launch:Launchpad) -> Bool {
        guard let context, item == launch.selected, context == binding(launch),
              item.map({ !launch.pasteRejected($0) }) ?? true else { return false }
        return result?.canUse(in:context) ?? true
    }
    func choose(_ model:ModelProfile) {
        guard !busy, prompt == nil else { return }
        fresh = false
        selected = model
        permission = false
        clearResult()
        refresh()
    }
    func toggleExample() {
        guard !busy, prompt == nil, context != nil else { return }
        let next = otherNote ?? "The wallet team moved the review to Friday at 10 am.  Sam will check the offline screen first."
        otherNote = input
        showingExample.toggle()
        clearResult()
        input = next
    }
    func tidySpaces() {
        guard !busy, !oversized else { return }
        clearResult()
        let clean = input.split(separator:"\n",omittingEmptySubsequences:false)
            .map { $0.split(whereSeparator:\.isWhitespace).joined(separator:" ") }
            .joined(separator:"\n").trimmingCharacters(in:.whitespacesAndNewlines)
        guard !clean.isEmpty, clean != input else { notice = "The spacing already looks tidy."; return }
        do { try Lab.guardExample(clean) } catch { issue = ComputeProblem.privateText.rawValue; return }
        guard clean.count <= 1000 else { issue = "Shorten the note to fit the project draft."; return }
        tidy = clean
    }
    func use(_ launch:Launchpad) -> Bool {
        guard !showingExample else { return false }
        guard let item, let value = preview, matches(launch), !busy, prompt == nil,
              (try? launch.task(for:item).composed(value)) != nil else {
            issue = "The draft or account changed. Open Local AI again to review the current version."
            return false
        }
        launch.applySuggestion(value,to:item,ai:result != nil)
        return launch.details(for:item) == value
    }

    func chooseFile() {
        guard !busy, prompt == nil, panel == nil, let parent = NSApp.keyWindow else { return }
        let chooser = NSOpenPanel()
        chooser.title = "Choose a " + selected.name + " model"
        chooser.message = "Choose the matching GGUF or Ollama model file. AgentHub checks the exact size and SHA-256. No folder is scanned."
        chooser.prompt = "Review file"
        chooser.allowsMultipleSelection = false
        chooser.canChooseDirectories = false
        chooser.canChooseFiles = true
        chooser.resolvesAliases = false
        chooser.canCreateDirectories = false
        let id = visit, target = selected
        panel = chooser
        chooser.beginSheetModal(for:parent) { [weak self] response in
            guard let self, self.visit == id, self.selected == target else { return }
            self.panel = nil
            guard response == .OK, let url = chooser.url else { return }
            self.prompt = .file(target,url)
        }
    }

    func decline() {
        prompt = nil
        notice = "No change made. Your draft is still here."
    }
    func confirm(_ action:Prompt) {
        guard !busy, prompt == action, action.model == selected else { return }
        prompt = nil
        clearResult()
        let id = UUID()
        jobID = id
        let start = TransferProgress(bytes:0,total:action.model.size)
        if !action.isRemoval { progress = action.isFile ? .verifying(start) : .downloading(start) }
        let update = updateFor(id)
        work = Task { [weak self] in
            do {
                switch action {
                case .remove(let model):
                    try await LocalService.shared.remove(model,confirmed:true)
                case .file(let model,let file):
                    try await LocalService.shared.install(model,from:file,confirmed:true,progress:update)
                case .download(let model):
                    try await LocalService.shared.install(model,confirmed:true,progress:update)
                }
                guard let self, self.jobID == id else { return }
                self.finish(id)
                self.permission = false
                self.notice = action.isRemoval ? "Removed the app’s copy." : "Size and SHA-256 verified. Enable local processing to use it."
            } catch { self?.failed(error,id:id) }
        }
    }

    func generate() {
        resources = .current()
        guard let context, canRun else { return }
        clearResult()
        let id = UUID(), model = selected, kind = job, note = input
        let cloud:CloudState = mode == .limit ? .quotaExhausted : .available
        let explicit = mode == .local, allowed = permission
        jobID = id
        progress = .verifying(.init(bytes:0,total:model.size))
        let update = updateFor(id)
        work = Task { [weak self] in
            do {
                let output = try await LocalService.shared.generate(model:model,job:kind,note:note,in:context,
                    cloud:cloud,allowed:allowed,explicitLocal:explicit,progress:update)
                guard let self, self.jobID == id, self.context == context else { return }
                self.finish(id)
                guard !Task.isCancelled,self.permission, self.input == note, self.job == kind, self.selected == model,
                      self.mode == (explicit ? .local : .limit) else { return }
                self.result = output
            } catch { self?.failed(error,id:id) }
        }
    }

    func cancel() {
        guard busy, let work else { return }
        work.cancel()
        notice = "Stopping local work…"
    }

    private func updateFor(_ id:UUID) -> LocalProgress {
        { [weak self] value in
            Task { @MainActor [weak self] in
                guard let self, self.jobID == id else { return }
                guard let previous = self.progress, value.follows(previous) else { return }
                self.progress = value
            }
        }
    }
    private func clearResult() {
        result = nil
        tidy = nil
        issue = nil
        notice = nil
    }
    private func failed(_ error:Error,id:UUID) {
        guard jobID == id else { return }
        finish(id)
        if error is CancellationError { notice = ComputeProblem.aborted.rawValue }
        else if let e = error as? MacResources.Pause { issue = e.rawValue }
        else { issue = (error as? ComputeProblem ?? .storage).rawValue }
    }
    private func finish(_ id:UUID) {
        guard jobID == id else { return }
        jobID = nil
        work = nil
        progress = nil
        notice = nil
        refresh()
    }

    func close() {
        visit = UUID()
        inventoryRequest = nil
        otherNote = nil
        showingExample = false
        work?.cancel()
        work = nil
        jobID = nil
        panel?.cancel(nil)
        panel = nil
        progress = nil
        permission = false
        input = ""
        item = nil
        context = nil
        prompt = nil
        projectCaption = ""
        accountCaption = ""
        installed = []
        available = []
        clearResult()
    }
}
