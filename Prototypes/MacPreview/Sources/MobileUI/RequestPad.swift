import Foundation
import Observation
#if SWIFT_PACKAGE
import RequestCore
#endif

/// In-memory only. A label is an organisational boundary, never proof of identity.
struct RequestDraft:Equatable {
    var intent:RequestIntent = .ask
    var detail = ""
}

struct ReviewedRequest:Equatable {
    let id = UUID()
    let text:String
}

/// Each presentation gets a new session. A delayed control from a dismissed
/// sheet cannot write to the clipboard, including after an unlock or A-B-A switch.
@MainActor @Observable final class RequestPad:Identifiable {
    let id = UUID()
    let owner:UUID
    private(set) var draft:RequestDraft { didSet { revision &+= 1 } }
    private(set) var review:ReviewedRequest?
    private(set) var rejection:String? { didSet { if oldValue != rejection { revision &+= 1 } } }
    private(set) var revision:UInt64 = 0
    private(set) var fieldID = 0
    private(set) var copied = false
    private(set) var failed = false
    private(set) var closed = false

    init(owner:UUID,draft:RequestDraft) {
        self.owner = owner
        self.draft = draft
    }

    private static func issue(_ input:String) -> String? {
        if input.utf8.count > 8_192 || input.count > 1_000 {
            return "Use up to 1,000 characters. Try a shorter message."
        }
        do { try RequestSafety.check(input) }
        catch {
            switch error {
            case .large: return "Try a shorter message."
            case .controls: return "Remove hidden characters and try again."
            case .sensitive: return "This may contain a key, code or recovery phrase. Leave private details out."
            }
        }
        return nil
    }

    var ready:Bool {
        !closed && rejection == nil && !draft.detail.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
    }
    func edit() {
        review = nil
        failed = false
        copied = false
    }
    func update(_ text:String) {
        guard !closed, !copied, review == nil else { return }
        rejection = Self.issue(text)
        guard rejection == nil else {
            // Drop the native editor's rejected input and keep the last accepted value.
            fieldID &+= 1
            return
        }
        draft.detail = text
    }
    func keepPrevious() {
        guard !closed else { return }
        rejection = nil
    }
    func choose(_ intent:RequestIntent) {
        guard !closed, !copied, review == nil else { return }
        draft.intent = intent
    }
    func clear() {
        guard !closed else { return }
        edit()
        rejection = nil
        draft = RequestDraft()
        fieldID &+= 1
    }
    private func prepared() -> String? {
        guard ready, Self.issue(draft.detail) == nil else { return nil }
        return try? draft.intent.format(draft.detail)
    }
    func preview() {
        guard !copied, review == nil, let text = prepared() else { return }
        failed = false
        review = ReviewedRequest(text:text)
    }
    @discardableResult
    func copy(_ receipt:ReviewedRequest, account:UUID, using write:(String)->Bool) -> Bool {
        guard account == owner, !closed, receipt == review, receipt.text == prepared() else { return false }
        // Consume before calling out. A rejected write requires a fresh review too.
        review = nil
        copied = write(receipt.text)
        failed = !copied
        return copied
    }
    func close() {
        edit()
        closed = true
    }
}
