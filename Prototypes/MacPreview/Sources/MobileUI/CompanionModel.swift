import Foundation
import Observation
#if SWIFT_PACKAGE
import RequestCore
#endif

/// Local companion state. Switching a label never transfers a draft. No
/// device identifiers, credentials, commands or file contents enter this model.
public struct CompanionItem: Hashable, Identifiable, Sendable {
    public enum Kind: String, Sendable { case question = "Question", review = "Review", note = "Update" }
    public let id,project,agent,symbol,title,question:String
    public let kind:Kind
    public let choices:[String]
    var urgent:Bool { id == "wallet" }
    var initialOwner:Teammate { id == "atlas" ? .sam : id == "beacon" ? .noor : .me }
    static let samples:[Self] = [
        Self(id:"wallet",project:"Wallet Studio",agent:"Codex",symbol:"wallet.bifold",title:"Which balance goes first?",
             question:"The home screen has room for one large number. Should I lead with the available balance or the total?",
             kind:.question,choices:["Show available, then total below","Show the total first","Show both side by side"]),
        Self(id:"atlas",project:"Atlas Studio",agent:"Claude Code",symbol:"mountain.2",title:"Review the new start screen",
             question:"The proposed layout puts recent projects above templates. Would you like to review a preview before the layout changes?",
             kind:.review,choices:["Show me a preview first","Keep the current layout","Explain the change"]),
        Self(id:"beacon",project:"Beacon API",agent:"Codex",symbol:"chevron.left.forwardslash.chevron.right",title:"What should happen offline?",
             question:"If a device loses its connection, should the form save the unfinished message or ask before clearing it?",
             kind:.question,choices:["Keep it as a draft","Ask before clearing","Explain the options"]),
        Self(id:"notes",project:"Daily Notes",agent:"Gemini",symbol:"book",title:"A draft is ready",
             question:"The sample summary is ready to read on your Mac. No action is needed here.",kind:.note,choices:[])
    ]
}

enum Teammate:String,CaseIterable,Sendable,Identifiable {
    case me = "You", sam = "Sam", noor = "Noor"
    var id:Self { self }
}

struct AssignmentReview:Identifiable,Equatable,Sendable {
    let id = UUID()
    let key:DraftKey
    let from,to:Teammate
    let revision:UInt64
}
/// A quick reply may replace typed text only after a separate, current choice.
struct ChoiceReview:Identifiable,Equatable,Sendable {
    let id = UUID()
    let key:DraftKey
    let text:String
    let revision:UInt64
}
/// A row in the draft tray is valid only for the account and editing session
/// in which it was displayed. Both Resume and Discard use that same snapshot.
struct DraftTicket:Sendable {
    let key:DraftKey
    let revision:UInt64
}

struct MobileProfile:Identifiable,Hashable,Sendable {
    let id:UUID
    let name:String
    init(_ name:String) { id = UUID(); self.name = name }
}

struct DraftKey:Hashable,Sendable {
    let account:UUID
    let item:String
}
struct MobileReply:Identifiable,Equatable,Sendable {
    let id:UUID
    let key:DraftKey
    let text:String
    let revision:UInt64
}

@MainActor @Observable public final class CompanionModel {
    enum Folder:String,CaseIterable,Identifiable {
        case pending = "Open", all = "All", done = "Replied"
        var id:Self { self }
    }
    enum TeamFilter:String,CaseIterable,Identifiable {
        case everyone = "Everyone", mine = "Mine", urgent = "Urgent"
        var id:Self { self }
    }
    private struct Position {
        var selected:String?
        var filter = ""
        var folder = Folder.pending
        var team = TeamFilter.everyone
    }
    var team = TeamFilter.everyone
    var compact = false
    var focused = false
    var assignment:AssignmentReview?
    var choiceReview:ChoiceReview?
    private var rejectedPastes = Set<DraftKey>()
    private(set) var editorRevision:UInt64 = 0
    var setupSteps = Set<Int>()
    private var positions = [UUID:Position]()
    private var owners = [DraftKey:Teammate]()
    private var previousOwners = [DraftKey:Teammate]()
    let items = CompanionItem.samples
    private(set) var profiles = [MobileProfile("Personal"),MobileProfile("Study")]
    let nameMemory:NameMemory
    var selected:String?
    var filter = ""
    var folder = Folder.pending
    var searchActive = false
    private(set) var account = UUID()
    var lastAction:String?
    var review:MobileReply?
    private(set) var showsProjectHome = true
    var privacy = false {
        didSet {
            if privacy != oldValue { requestWindow = nil }
        }
    }
    func openProjectHome() {
        back()
        searchActive = false
        showsProjectHome = true
    }
    func openPracticeInbox() {
        back()
        showsProjectHome = false
    }
    private var books = [UUID:RequestBook]()
    var requestWindow:RequestWindow? {
        didSet {
            if let previous = oldValue, previous !== requestWindow {
                previous.close()
                books[previous.owner] = previous.book
            }
        }
    }
    var requestPad:RequestPad? { requestWindow?.pad }
    var requestRows:[ProjectDraftRow] { books[account]?.drafts(masked:privacy) ?? [] }
    var projectRows:[ProjectDraftRow] {
        books[account]?.rows(masked:privacy).filter { !$0.isQuick || $0.hasText } ?? []
    }
    func matchingProjects(_ query:String) -> [ProjectDraftRow] {
        ProjectDraftRow.filter(projectRows,by:query)
    }
    var hasRequest:Bool { !requestRows.isEmpty }
    var draftTotal:Int { unfinishedCount + requestRows.count }
    private struct ResumeTarget {
        let owner:UUID
        let project:UUID
    }
    private var resumeTarget:ResumeTarget?

    // Resume only the chosen project when the tray closes. Switching accounts
    // or locking in the meantime revokes the target, even after switching back.
    func resumeRequest(owner:UUID,project:UUID? = nil) {
        guard showsDrafts, owner == account, requestWindow == nil else { return }
        let drafts = requestRows
        guard let id = project ?? drafts.first?.id, drafts.contains(where:{ $0.id == id }) else { return }
        resumeTarget = ResumeTarget(owner:owner,project:id)
        showsDrafts = false
    }
    func draftsDismissed() {
        defer { resumeTarget = nil }
        guard let target = resumeTarget, target.owner == account,
              !showsDrafts, !showsAccounts, !showSetup, requestWindow == nil,
              requestRows.contains(where:{ $0.id == target.project }) else { return }
        startRequest(project:target.project)
    }
    func profiles(matching query:String) -> [MobileProfile] {
        // Match visible labels only. Do not expose private names to search.
        let terms = query.prefix(80).split(whereSeparator:\.isWhitespace)
        return profiles.filter { profile in
            let display = title(profile.id)
            return terms.allSatisfy { display.localizedStandardContains(String($0)) }
        }
    }
    func startRequest(project:UUID? = nil,addingProjects:Bool = false) {
        guard requestWindow == nil, !showsDrafts, !showsAccounts, !showSetup else { return }
        let book = books[account] ?? RequestBook()
        if addingProjects && (privacy || project != nil || book.rows(masked:false).count > ProjectNames.limit) { return }
        if let project, !projectRows.contains(where:{ $0.id == project }) { return }
        searchActive = false
        resumeTarget = nil
        let session = RequestWindow(owner:account,book:book,masked:privacy,project:project,addingProjects:addingProjects)
        session.namesChanged = { [weak self,weak session] in
            guard let self, let session, requestWindow === session, !session.closed, account == session.owner else { return }
            books[session.owner] = session.book
            namesDidChange()
        }
        requestWindow = session
    }
    var showsAccounts = false
    var showsDrafts = false
    var showSetup = false
    private struct Draft {
        let text:String
        let edited:UInt64
    }
    private var drafts = [DraftKey:Draft]()
    private var answers = [DraftKey:String]()
    private var revision:UInt64 = 0
    var current:CompanionItem? { items.first { $0.id == selected } }
    public convenience init() { self.init(nameFile:nil) }
    init(nameFile:NameFile?) {
        nameMemory = NameMemory(file:nameFile)
        account = profiles[0].id
    }

    func loadNames() async {
        await nameMemory.load { names in
            let restored = names.accounts.map { MobileProfile($0.name) }
            guard let first = restored.first else { return }
            profiles = restored
            account = first.id
            for (profile,row) in zip(restored,names.accounts) {
                books[profile.id] = RequestBook(names:row.projects)
            }
        }
    }

    private var namesOnly:NameList {
        NameList(accounts:profiles.map { profile in
            NameList.Account(name:profile.name,projects:books[profile.id]?.names ?? [])
        })
    }

    private func namesDidChange() {
        if nameMemory.savingEnabled { nameMemory.save(namesOnly) }
    }
    func rememberNames() { nameMemory.save(namesOnly,explicit:true) }
    func forgetNames() { nameMemory.forget() }

    var matches:[CompanionItem] {
        let terms = filter.prefix(120).split(whereSeparator:\.isWhitespace)
        return items.filter {
            let answered = answer($0) != nil
            switch folder {
            case .pending: if answered || $0.kind == .note { return false }
            case .done: if !answered { return false }
            case .all:break
            }
            if team == .mine && assignee($0) != .me { return false }
            if team == .urgent && !$0.urgent { return false }
            if terms.isEmpty { return true }
            let context = [$0.title,$0.project,$0.agent,$0.kind.rawValue,$0.question,assignee($0).rawValue,$0.urgent ? "Urgent" : ""].joined(separator:" ")
            return terms.allSatisfy { context.localizedStandardContains(String($0)) }
        }
    }
    /// Reconcile only user edits to the filters. A reply or handoff may also
    /// remove a match, but the user still needs that detail for Undo.
    func filterInbox(query:String? = nil,show:Folder? = nil,owner:TeamFilter? = nil) {
        if let query { filter = String(query.prefix(120)) }
        if let show { folder = show }
        if let owner { team = owner }
        if let current, !matches.contains(current) { back() }
    }
    private func isOpen(_ item:CompanionItem) -> Bool { item.kind != .note && answer(item) == nil }
    public var pendingCount:Int { items.filter { isOpen($0) }.count }
    var myQueueCount:Int { items.filter { isOpen($0) && assignee($0) == .me }.count }
    var showingMyQueue:Bool { folder == .pending && team == .mine && filter.isEmpty }

    /// This shortcut always opens the whole queue for this account, even
    /// when a search, another owner, or the Replied folder is active.
    func toggleMyQueue() {
        searchActive = false
        filterInbox(query:"",show:.pending,owner:showingMyQueue ? .everyone : .mine)
    }

    /// The iPad suggestion and the next button after a reply use the same
    /// visible set. An urgent request for you comes first, then recent drafts.
    var nextRequest:CompanionItem? {
        let available = matches.filter { $0 != current && isOpen($0) }
        return available.first { $0.urgent && assignee($0) == .me }
            ?? draftsHere.first { available.contains($0) }
            ?? available.first { assignee($0) == .me } ?? available.first
    }
    func title(_ id:UUID) -> String {
        guard let i = profiles.firstIndex(where:{$0.id == id}) else { return "Choose account" }
        return privacy ? "Account \(i+1)" : profiles[i].name
    }
    var accountTitle:String { title(account) }
    public var activeLabel:String { accountTitle }
    private func key(_ item:CompanionItem) -> DraftKey { DraftKey(account:account,item:item.id) }
    func draft(_ item:CompanionItem) -> String { drafts[key(item)]?.text ?? "" }
    func answer(_ item:CompanionItem) -> String? { answers[key(item)] }
    public var unfinishedCount:Int { draftsHere.count }
    var draftsHere:[CompanionItem] {
        items.filter { drafts[key($0)] != nil }.sorted {
            (drafts[key($0)]?.edited ?? 0) > (drafts[key($1)]?.edited ?? 0)
        }
    }
    func assignee(_ item:CompanionItem) -> Teammate { owners[key(item)] ?? item.initialOwner }
    func canUndoAssignment(_ item:CompanionItem) -> Bool { previousOwners[key(item)] != nil }
    @discardableResult func proposeAssignment(_ item:CompanionItem,to person:Teammate) -> AssignmentReview? {
        guard current == item, item.kind != .note, answer(item) == nil, person != assignee(item) else { return nil }
        invalidateDecision()
        let prompt = AssignmentReview(key:key(item),from:assignee(item),to:person,revision:revision)
        assignment = prompt
        return prompt
    }
    @discardableResult func acceptAssignment(_ ticket:AssignmentReview) -> Bool {
        guard let item = current, assignment == ticket, ticket.key == key(item), revision == ticket.revision,
              ticket.from == assignee(item), item.kind != .note, answer(item) == nil else { return false }
        previousOwners[ticket.key] = ticket.from
        owners[ticket.key] = ticket.to
        invalidateDecision()
        lastAction = "Owner changed in this preview. Nobody was notified."
        return true
    }
    func undoAssignment(_ item:CompanionItem) {
        guard current == item, let old = previousOwners.removeValue(forKey:key(item)) else { return }
        owners[key(item)] = old
        invalidateDecision()
        lastAction = "Previous owner restored."
    }
    func draftTicket(_ item:CompanionItem) -> DraftTicket { .init(key:key(item),revision:revision) }
    private func currentDraft(_ ticket:DraftTicket) -> CompanionItem? {
        guard ticket.key.account == account, ticket.revision == revision,
              drafts[ticket.key] != nil else { return nil }
        return items.first { $0.id == ticket.key.item && isOpen($0) }
    }
    @discardableResult func resumeDraft(_ ticket:DraftTicket) -> Bool {
        guard let item = currentDraft(ticket) else { return false }
        // Keep a compatible search. Otherwise make the restored item visible
        // next to the editor on iPad and on return to the inbox on iPhone.
        let hidden = !matches.contains(item)
        if hidden { filterInbox(query:"",show:.pending,owner:.everyone) }
        select(item)
        if hidden { lastAction = "Showing all open requests so you can see this draft." }
        showsDrafts = false
        return true
    }
    @discardableResult func discardIfCurrent(_ ticket:DraftTicket) -> Bool {
        guard let item = currentDraft(ticket) else { return false }
        discard(item)
        return true
    }
    private func invalidateDecision() {
        review = nil
        assignment = nil
        choiceReview = nil
        revision &+= 1
    }
    func changeAccount(_ id:UUID) {
        guard profiles.contains(where:{$0.id == id}), account != id else { return }
        positions[account] = Position(selected:selected,filter:String(filter.prefix(120)),folder:folder,team:team)
        clearOverlays()
        account = id
        lastAction = nil
        let next = positions[id] ?? Position()
        selected = next.selected
        folder = next.folder
        filter = next.filter
        team = next.team
        focused = false
        setupSteps.removeAll()
    }
    @discardableResult func addLabel(_ text:String) -> Bool {
        guard !text.contains(where:\.isNewline) else { return false }
        return addLabels(text)
    }
    enum LabelIssue:Error,Equatable {
        case empty, length, limit(Int), privateText, invalid(Int), duplicate(Int)
        var message:String {
            switch self {
            case .empty: "Add at least one label."
            case .length: "Try a smaller list."
            case .limit(let count): "Room for \(count) more. Add fewer labels."
            case .privateText: "Leave out private information, passwords and recovery words."
            case .invalid(let line): "Line \(line) needs a short nickname. Use up to 28 letters, numbers, spaces or hyphens."
            case .duplicate(let line): "Line \(line) repeats a label. Try a different name."
            }
        }
    }

    func proposedLabels(_ text:String) throws(LabelIssue) -> [String] {
        try Self.validatedLabels(text,existing:profiles.map(\.name))
    }

    nonisolated static func validatedLabels(_ text:String,existing:[String]) throws(LabelIssue) -> [String] {
        guard text.utf8.count <= 3300 else { throw .length }
        let lines = text.split(omittingEmptySubsequences:false,whereSeparator:\.isNewline)
        var batch = [String]()
        var seen = Set(existing.map { $0.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:nil) })
        let words = lines.flatMap { $0.split(whereSeparator:\.isWhitespace) }
        guard !Self.couldBePhrase(words) else { throw .privateText }
        for (index,raw) in lines.enumerated() {
            if raw.isEmpty { continue }
            let label = raw.precomposedStringWithCompatibilityMapping.split(separator:" ").joined(separator:" ")
            guard (1...28).contains(label.count), label.utf8.count <= 106,
                  label.unicodeScalars.allSatisfy({CharacterSet.alphanumerics.contains($0) || " -".unicodeScalars.contains($0)}),
                  label.first?.isLetter == true || label.first?.isNumber == true else { throw .invalid(index + 1) }
            guard label.range(of:#"(?i)password|token|secret|^sk-|api[ -]?key|bearer|^\p{Nd}{4,12}$|[a-z0-9-]{22,}"#,options:.regularExpression) == nil,
                  (try? RequestSafety.check(label)) != nil else { throw .privateText }
            guard seen.insert(label.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:nil)).inserted else {
                throw .duplicate(index + 1)
            }
            batch.append(label)
        }
        guard !batch.isEmpty else { throw .empty }
        guard existing.count + batch.count <= 32 else { throw .limit(32 - existing.count) }
        return batch
    }
    @discardableResult func addLabels(_ text:String) -> Bool {
        guard let names = try? proposedLabels(text) else { return false }
        let batch = names.map(MobileProfile.init)
        guard let first = batch.first else { return false }
        profiles.append(contentsOf:batch)
        namesDidChange()
        changeAccount(first.id)
        return true
    }
    nonisolated static func couldBePhrase(_ words:[Substring]) -> Bool {
        [12,15,18,21,24].contains(words.count) && words.allSatisfy { (3...8).contains($0.count) && $0.allSatisfy { $0.isASCII && $0.isLowercase } }
    }
    func select(_ item:CompanionItem) {
        guard items.contains(item) else { return }
        showsProjectHome = false
        invalidateDecision()
        lastAction = nil
        selected = item.id
        searchActive = false
    }
    func back() {
        invalidateDecision()
        selected = nil
        focused = false
        lastAction = nil
    }
    func choose(_ text:String,for item:CompanionItem,owner:UUID) {
        guard owner == account, current == item, item.kind != .note,
              item.choices.contains(text), answer(item) == nil else { return }
        let existing = draft(item)
        if existing.isEmpty || item.choices.contains(existing) {
            update(text,for:item,owner:owner)
        } else {
            invalidateDecision()
            choiceReview = ChoiceReview(key:key(item),text:text,revision:revision)
        }
    }
    @discardableResult func acceptChoice(_ choice:ChoiceReview) -> Bool {
        guard let item = current, choice == choiceReview, choice.key == key(item),
              choice.revision == revision, item.choices.contains(choice.text), answer(item) == nil else { return false }
        update(choice.text,for:item,owner:choice.key.account)
        return true
    }
    func rejectedPaste(_ item:CompanionItem) -> Bool { rejectedPastes.contains(key(item)) }
    func keepDraft(_ item:CompanionItem,owner:UUID) {
        guard owner == account, current == item, rejectedPastes.remove(key(item)) != nil else { return }
        invalidateDecision()
        lastAction = nil
    }
    func update(_ text:String, for item:CompanionItem, owner:UUID) {
        guard owner == account, current == item, item.kind != .note, answer(item) == nil else { return }
        // Dismissing a keyboard can commit the existing value again. An
        // identical commit must not dismiss a review that was just presented.
        if (choiceReview != nil || review != nil || assignment != nil), text.utf8.count <= 8192,
           !rejectedPaste(item), draft(item).utf8.elementsEqual(text.utf8) { return }
        invalidateDecision()
        lastAction = nil
        if text.utf8.count > 8192 {
            rejectedPastes.insert(key(item))
            // Reset the field's native editing buffer to the preserved value.
            editorRevision &+= 1
            lastAction = pasteExplanation(item)
        } else {
            rejectedPastes.remove(key(item))
            drafts[key(item)] = text.isEmpty ? nil : Draft(text:text,edited:revision)
        }
    }
    private func pasteExplanation(_ item:CompanionItem) -> String {
        draft(item).isEmpty ? "That paste was too long. Try a shorter reply." :
            "That paste was too long. Edit the reply below or keep your previous draft."
    }
    func discard(_ item:CompanionItem) {
        invalidateDecision()
        drafts[key(item)] = nil
        rejectedPastes.remove(key(item))
        lastAction = nil
    }
    func problem(_ item:CompanionItem) -> String? {
        if rejectedPaste(item) { return pasteExplanation(item) }
        let text = draft(item)
        if text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { return "Choose an answer or type a reply." }
        if text.count > 1000 { return "Shorten your reply to 1,000 characters." }
        let pattern = #"(?i)(?:sk-[a-z0-9_-]{8,}|(?:login code|verification code|one.time code|recovery code)\s*[:= ]\s*\d{4,}|(?:login code|verification code|one.time code|password|token|api[ _-]?key|secret|seed phrase|recovery phrase)\s*[:=]|bearer\s+\S+|[a-z0-9_-]{36,}|-----BEGIN|gh[pousr]_\S+)"#
        if Self.couldBePhrase(text.split(whereSeparator:\.isWhitespace)) ||
           text.range(of:pattern,options:.regularExpression) != nil ||
           text.unicodeScalars.contains(where:{ $0.properties.generalCategory == .format || (127...159).contains($0.value) || ($0.value < 32 && ![9,10,13].contains($0.value)) }) {
            return "Keep keys, login details and hidden characters out of replies."
        }
        return nil
    }
    func preview(_ item:CompanionItem) {
        guard item == current, item.kind != .note, answer(item) == nil, problem(item) == nil else { return }
        invalidateDecision()
        review = MobileReply(id:UUID(),key:key(item),text:draft(item),revision:revision)
    }
    @discardableResult func confirm(_ request:MobileReply) -> Bool {
        guard let item = current, request == review, request.revision == revision,
              request.key == key(item), draft(item) == request.text, problem(item) == nil, answer(item) == nil else { return false }
        answers[request.key] = request.text
        discard(item)
        lastAction = "Sample reply saved. Nothing was sent."
        return true
    }
    func undo(_ item:CompanionItem) {
        guard current == item,let previous = answers.removeValue(forKey:key(item)) else { return }
        invalidateDecision()
        drafts[key(item)] = Draft(text:previous,edited:revision)
        lastAction = "Reply restored as a draft."
    }
    public func clearOverlays() {
        resumeTarget = nil
        requestWindow = nil
        invalidateDecision()
        showsDrafts = false
        showsAccounts = false
        showSetup = false
        searchActive = false
    }
    func next() {
        guard let next = nextRequest else { back(); return }
        select(next)
    }
}

#if PREVIEW_QA
extension CompanionModel {
    public func prepareExample(_ index:Int) {
        guard items.indices.contains(index) else { return }
        let item = items[index]
        select(item)
        if let first = item.choices.first { update(first,for:item,owner:account) }
    }
    public var hasCurrent:Bool { current != nil }
    public var selectedReply:String { current.map(draft) ?? "" }
    public var exampleAnswered:Bool { current.flatMap(answer) != nil }
    public func exampleReview() { if let current { preview(current) } }
    public var usingCompactRows:Bool { compact }
    public var focusedOnReply:Bool { focused }
    public var ownerName:String? { current.map { assignee($0).rawValue } }
    public var markedCount:Int { setupSteps.count }
    public func openSetupExample() { showSetup = true }
    public func exampleHandoff() { if let current { proposeAssignment(current,to:.sam) } }
    public func showAccountsExample() { showsAccounts = true }
    public func closeExample() { clearOverlays(); back() }
}
#endif
