import Foundation
import Observation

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
struct DiscardTicket:Identifiable,Sendable {
    let id = UUID()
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
        case pending = "Needs you", all = "All", done = "Replied"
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
    var profiles = [MobileProfile("Personal"),MobileProfile("Study")]
    var selected:String?
    var filter = ""
    var folder = Folder.pending
    var searchActive = false
    private(set) var account = UUID()
    var lastAction:String?
    var review:MobileReply?
    var privacy = false
    var showsAccounts = false
    var showsDrafts = false
    var showSetup = false
    private var drafts = [DraftKey:String]()
    private var answers = [DraftKey:String]()
    private var revision:UInt64 = 0
    var current:CompanionItem? { items.first { $0.id == selected } }
    public init() { account = profiles[0].id }

    var matches:[CompanionItem] {
        items.filter {
            let answered = answer($0) != nil
            switch folder {
            case .pending: if answered || $0.kind == .note { return false }
            case .done: if !answered { return false }
            case .all:break
            }
            if team == .mine && assignee($0) != .me { return false }
            if team == .urgent && !$0.urgent { return false }
            let context = [$0.title,$0.project,$0.agent,$0.kind.rawValue,$0.question,assignee($0).rawValue,$0.urgent ? "Urgent" : ""].joined(separator:" ")
            return filter.prefix(120).split(whereSeparator:\.isWhitespace).allSatisfy { context.localizedStandardContains(String($0)) }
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
    public var pendingCount:Int { items.filter { $0.kind != .note && answer($0) == nil }.count }
    func title(_ id:UUID) -> String {
        guard let i = profiles.firstIndex(where:{$0.id == id}) else { return "Choose account" }
        return privacy ? "Account \(i+1)" : profiles[i].name
    }
    var accountTitle:String { title(account) }
    public var activeLabel:String { accountTitle }
    private func key(_ item:CompanionItem) -> DraftKey { DraftKey(account:account,item:item.id) }
    func draft(_ item:CompanionItem) -> String { drafts[key(item)] ?? "" }
    func answer(_ item:CompanionItem) -> String? { answers[key(item)] }
    public var unfinishedCount:Int { draftsHere.count }
    var draftsHere:[CompanionItem] { items.filter { !draft($0).isEmpty } }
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
        lastAction = "Assigned here to " + ticket.to.rawValue + ". Nobody was notified."
        return true
    }
    func undoAssignment(_ item:CompanionItem) {
        guard current == item, let old = previousOwners.removeValue(forKey:key(item)) else { return }
        owners[key(item)] = old
        invalidateDecision()
        lastAction = "Previous owner restored."
    }
    func discardTicket(_ item:CompanionItem) -> DiscardTicket { .init(key:key(item),revision:revision) }
    @discardableResult func discardIfCurrent(_ ticket:DiscardTicket) -> Bool {
        guard ticket.key.account == account, ticket.revision == revision,
              let item = draftsHere.first(where:{ $0.id == ticket.key.item }) else { return false }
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
    @discardableResult func addLabels(_ text:String) -> Bool {
        guard text.utf8.count <= 3300 else { return false }
        let lines = text.split(whereSeparator:\.isNewline)
        guard !lines.isEmpty, profiles.count + lines.count <= 32 else { return false }
        var batch = [MobileProfile]()
        var seen = Set(profiles.map { $0.name.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:nil) })
        let words = lines.flatMap { $0.split(whereSeparator:\.isWhitespace) }
        if Self.couldBePhrase(words) { return false }
        for raw in lines {
            let label = raw.precomposedStringWithCompatibilityMapping.split(separator:" ").joined(separator:" ")
            guard (1...28).contains(label.count), label.utf8.count <= 106,
                  label.unicodeScalars.allSatisfy({CharacterSet.alphanumerics.contains($0) || " -".unicodeScalars.contains($0)}),
                  label.first?.isLetter == true || label.first?.isNumber == true,
                  label.range(of:#"(?i)password|token|secret|^sk-|api[ -]?key|[a-z0-9-]{22,}"#,options:.regularExpression) == nil,
                  seen.insert(label.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:nil)).inserted else { return false }
            batch.append(MobileProfile(label))
        }
        guard let first = batch.first else { return false }
        profiles.append(contentsOf:batch)
        changeAccount(first.id)
        return true
    }
    private static func couldBePhrase(_ words:[Substring]) -> Bool {
        [12,15,18,21,24].contains(words.count) && words.allSatisfy { (3...8).contains($0.count) && $0.allSatisfy { $0.isASCII && $0.isLowercase } }
    }
    func select(_ item:CompanionItem) {
        guard items.contains(item) else { return }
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
        invalidateDecision()
        lastAction = nil
        if text.utf8.count > 8192 {
            rejectedPastes.insert(key(item))
            // Reset the field's native editing buffer to the preserved value.
            editorRevision &+= 1
            lastAction = pasteExplanation(item)
        } else {
            rejectedPastes.remove(key(item))
            drafts[key(item)] = text.isEmpty ? nil : text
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
        drafts[key(item)] = previous
        revision &+= 1
        review = nil
        lastAction = "Reply restored as a draft."
    }
    public func clearOverlays() {
        invalidateDecision()
        showsDrafts = false
        showsAccounts = false
        showSetup = false
        searchActive = false
    }
    func next() {
        guard let next = matches.first(where:{$0.kind != .note && answer($0) == nil && $0 != current}) else { back(); return }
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
