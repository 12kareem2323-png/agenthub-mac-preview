import Foundation
import Observation
#if SWIFT_PACKAGE
import RequestCore
#endif

/// Public-facing rows never include the text of a request. Matching uses the
/// same title the person sees, including when account names are hidden.
struct ProjectDraftRow:Identifiable,Equatable {
    let id:UUID
    let number:Int
    let title:String
    let intent:RequestIntent
    let hasText:Bool
    var isQuick:Bool { number == 0 }

    static func filter(_ rows:[Self],by phrase:String) -> [Self] {
        let terms = phrase.prefix(80).split(whereSeparator:\.isWhitespace)
        return rows.filter { row in terms.allSatisfy { row.title.localizedStandardContains(String($0)) } }
    }
}

/// One in-memory book per account. The first slot is always the free draft.
/// The labels can change, so lookups and resume actions always use an ID.
struct RequestBook {
    private struct Slot {
        let id = UUID()
        var name:String?
        var value = RequestDraft()
        var edited:UInt64 = 0
    }
    private var slots:[Slot]
    private var sequence:UInt64 = 0
    fileprivate var current:UUID

    init(names:[String] = []) {
        let first = Slot(name:nil)
        slots = [first] + names.map { Slot(name:$0) }
        current = first.id
    }

    var names:[String] { slots.compactMap(\.name) }
    fileprivate func item(_ id:UUID) -> RequestDraft? { slots.first { $0.id == id }?.value }

    func rows(masked:Bool,onlyDrafts:Bool = false) -> [ProjectDraftRow] {
        let indices = onlyDrafts ? slots.indices.sorted { slots[$0].edited > slots[$1].edited } : Array(slots.indices)
        return indices.compactMap { index in
            let slot = slots[index]
            let hasText = !slot.value.detail.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
            if onlyDrafts && !hasText { return nil }
            let title = slot.name.map { masked ? "Project \(index)" : $0 } ?? ProjectNames.quick
            return ProjectDraftRow(id:slot.id,number:index,title:title,intent:slot.value.intent,hasText:hasText)
        }
    }

    func drafts(masked:Bool) -> [ProjectDraftRow] { rows(masked:masked,onlyDrafts:true) }

    fileprivate mutating func save(_ value:RequestDraft) {
        guard let index = slots.firstIndex(where:{ $0.id == current }) else { return }
        let previous = slots[index].value
        guard previous.intent != value.intent || !previous.detail.utf8.elementsEqual(value.detail.utf8) else { return }
        sequence &+= 1
        slots[index].value = value
        slots[index].edited = sequence
    }

    fileprivate mutating func add(_ names:[String],moveQuick:Bool) {
        let new = names.map { Slot(name:$0) }
        guard let first = new.first else { return }
        let quick = slots[0].value
        if moveQuick { slots[0].value = RequestDraft() }
        slots.append(contentsOf:new)
        current = first.id
        if moveQuick { save(quick) }
    }

    fileprivate mutating func rename(_ name:String) {
        guard let index = slots.firstIndex(where:{ $0.id == current }), index > 0 else { return }
        slots[index].name = name
    }

    fileprivate mutating func removeEmpty() {
        guard let i = slots.firstIndex(where:{ $0.id == current }), i > 0, slots[i].value.detail.isEmpty else { return }
        slots.remove(at:i)
        current = slots[0].id
    }
}

enum ProjectNameAction { case add, nameQuick, rename }

struct ProjectNamePlan:Identifiable {
    let id = UUID()
    let names:[String]
    let action:ProjectNameAction
    fileprivate let session:UUID
    fileprivate let revision:UInt64
}

/// A scan belongs to one open editor and expires when its text or account changes.
struct ProjectScan:Identifiable,Equatable {
    let id = UUID()
    fileprivate let session:UUID
    fileprivate let revision:UInt64
}

/// The sheet has a stable identity while open. Every change of destination
/// gets a brand-new editor and retires all events from the previous one.
@MainActor @Observable final class RequestWindow:Identifiable {
    let id = UUID()
    let owner:UUID
    let masked:Bool
    let addingProjects:Bool
    private(set) var book:RequestBook
    private(set) var pad:RequestPad
    private(set) var closed = false
    private var scanner:ProjectScan?
    @ObservationIgnored var namesChanged:(()->Void)?

    init(owner:UUID,book:RequestBook,masked:Bool,project:UUID? = nil,addingProjects:Bool = false) {
        self.owner = owner
        self.masked = masked
        self.addingProjects = addingProjects
        var selected = book
        if let project, book.item(project) != nil { selected.current = project }
        self.book = selected
        pad = RequestPad(owner:owner,draft:selected.item(selected.current) ?? RequestDraft())
    }

    private var snapshot:RequestBook {
        var copy = book
        copy.save(pad.draft)
        return copy
    }
    var rows:[ProjectDraftRow] { snapshot.rows(masked:masked) }
    var active:ProjectDraftRow {
        let all = rows
        return all.first { $0.id == book.current } ?? all[0]
    }
    var full:Bool { book.names.count >= ProjectNames.limit }

    func matching(_ phrase:String) -> [ProjectDraftRow] {
        ProjectDraftRow.filter(rows,by:phrase)
    }

    func beginScan(from session:UUID) -> ProjectScan? {
        guard !closed, !masked, !full, !pad.closed, pad.id == session, pad.rejection == nil,
              scanner == nil else { return nil }
        let ticket = ProjectScan(session:session,revision:pad.revision)
        scanner = ticket
        return ticket
    }

    func mayScan(_ ticket:ProjectScan) -> Bool {
        scanner == ticket && !closed && !masked && !full && !pad.closed &&
            pad.id == ticket.session && pad.revision == ticket.revision && pad.rejection == nil
    }

    func cancelScan(_ ticket:ProjectScan) {
        if scanner == ticket { scanner = nil }
    }

    /// Only return validated text to the editable form. This cannot add
    /// projects, approve a request, open a link or contact the Mac.
    func readScan(_ text:String,from ticket:ProjectScan) throws(ProjectNames.Issue) -> String {
        defer { cancelScan(ticket) }
        guard mayScan(ticket) else { throw .stale }
        return try ProjectNames.readCode(text,existing:book.names).joined(separator:"\n")
    }

    func plan(_ raw:String,as action:ProjectNameAction) throws(ProjectNames.Issue) -> ProjectNamePlan {
        guard !closed, !pad.closed, pad.rejection == nil else { throw .stale }
        guard !masked else { throw .masked }
        var names = book.names
        if action == .nameQuick && !active.isQuick { throw .stale }
        if action == .rename {
            guard !active.isQuick else { throw .stale }
            names.remove(at:active.number - 1)
        }
        let proposed = try ProjectNames.propose(raw,existing:names)
        guard action == .add || proposed.count == 1 else { throw .one }
        return ProjectNamePlan(names:proposed,action:action,session:pad.id,revision:pad.revision)
    }

    @discardableResult
    func apply(_ plan:ProjectNamePlan) -> Bool {
        guard !closed, !masked, !pad.closed, pad.id == plan.session, pad.revision == plan.revision,
              pad.rejection == nil, let first = plan.names.first else { return false }
        book.save(pad.draft)
        switch plan.action {
        case .add: book.add(plan.names,moveQuick:false)
        case .nameQuick: book.add(plan.names,moveQuick:true)
        case .rename: book.rename(first)
        }
        replaceEditor()
        namesChanged?()
        return true
    }

    @discardableResult
    func select(_ project:UUID,from session:UUID) -> Bool {
        guard !closed, !pad.closed, session == pad.id, book.item(project) != nil else { return false }
        if project == book.current { return true }
        book.save(pad.draft)
        book.current = project
        replaceEditor()
        return true
    }

    @discardableResult
    func removeEmpty(from session:UUID) -> Bool {
        guard !closed, !masked, !pad.closed, session == pad.id, !active.isQuick,
              pad.draft.detail.isEmpty, pad.rejection == nil else { return false }
        book.save(pad.draft)
        book.removeEmpty()
        replaceEditor()
        namesChanged?()
        return true
    }

    private func replaceEditor() {
        scanner = nil
        pad.close()
        pad = RequestPad(owner:owner,draft:book.item(book.current) ?? RequestDraft())
    }

    func close() {
        guard !closed else { return }
        closed = true
        scanner = nil
        namesChanged = nil
        book.save(pad.draft)
        pad.close()
    }
}
