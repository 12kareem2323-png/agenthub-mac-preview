import Foundation
import Testing
@testable import MobileUI

@MainActor
@Suite("Team inbox routing")
struct TeamInboxTests {
    @Test func independentReturnPointsAndScopedQueries() {
        let m = CompanionModel(), a = m.account, b = m.profiles[1].id
        m.folder = .all
        m.filter = "  cOdeX   waLLet  "
        m.team = .mine
        m.select(m.items[0])
        m.update("Keep this draft",for:m.items[0],owner:a)
        m.changeAccount(b)
        #expect(m.current == nil && m.folder == .pending && m.filter.isEmpty)
        #expect(m.team == .everyone && m.draftsHere.isEmpty)
        m.select(m.items[1])
        m.changeAccount(a)
        #expect(m.current == m.items[0] && m.matches.count == 1 && m.team == .mine)
        #expect(m.draft(m.items[0]) == "Keep this draft")
        m.changeAccount(b)
        #expect(m.current == m.items[1] && m.draftsHere.isEmpty)
    }
    @Test func bulkLabelsAreAtomicAndBounded() {
        let m = CompanionModel(), before = m.profiles
        for bad in ["Study\nDesign", "Design\nDÉSIGN\nDésign", "Beta\nPersonAL", "test@example.net", "key\u{202E}", "one\nsk-fake","",String(repeating:"A",count:3400)] {
            #expect(!m.addLabels(bad))
            #expect(m.profiles == before && m.account == before[0].id)
        }
        #expect(m.addLabels("Studio 1\r\nMy   Projects\n\nفريق"))
        #expect(m.profiles.count == 5 && m.accountTitle == "Studio 1")
        #expect(m.profiles[3].name == "My Projects")
        #expect(!m.addLabels(" My   Projects   "))
        #expect(!m.addLabels((1...28).map { "Team \($0)" }.joined(separator:"\n")))
        m.privacy = true
        #expect(m.accountTitle == "Account 3")
    }
    @Test func assignmentIsScopedReversibleAndCancelsReview() throws {
        let m = CompanionModel(), row = m.items[0], owner = m.account
        m.select(row)
        m.update("Use both amounts",for:row,owner:owner)
        m.preview(row)
        let stale = try #require(m.review)
        let action = try #require(m.proposeAssignment(row,to:.sam))
        #expect(m.assignee(row) == .me && !m.confirm(stale))
        #expect(m.acceptAssignment(action) && m.assignee(row) == .sam)
        #expect(!m.acceptAssignment(action) && m.draft(row) == "Use both amounts")
        m.team = .mine
        #expect(!m.matches.contains(row))
        m.undoAssignment(row)
        #expect(m.matches.contains(row) && m.assignee(row) == .me)
        let old = try #require(m.proposeAssignment(row,to:.sam))
        m.changeAccount(m.profiles[1].id)
        #expect(!m.acceptAssignment(old) && m.assignee(row) == .me)
        m.changeAccount(owner)
        #expect(!m.acceptAssignment(old) && m.assignee(row) == .me)
    }
    @Test func lockRejectsPendingActions() throws {
        let m = CompanionModel(), row = m.items[0]
        m.select(row)
        let old = try #require(m.proposeAssignment(row,to:.sam))
        m.clearOverlays()
        #expect(!m.acceptAssignment(old))
        m.update("Review with me",for:row,owner:m.account)
        m.preview(row)
        let review = try #require(m.review)
        m.clearOverlays()
        #expect(!m.confirm(review) && m.draft(row) == "Review with me")
    }
    @Test func sameDraftCannotMoveToAnotherAccount() {
        let m = CompanionModel(), row = m.items[0], a = m.account
        m.select(row)
        m.update("First",for:row,owner:a)
        let stale = m.draftTicket(row)
        m.changeAccount(m.profiles[1].id)
        m.select(row)
        m.update("Second",for:row,owner:m.account)
        #expect(!m.discardIfCurrent(stale) && m.draft(row) == "Second")
        m.changeAccount(a)
        #expect(!m.discardIfCurrent(stale) && m.draft(row) == "First")
        let fresh = m.draftTicket(row)
        #expect(m.discardIfCurrent(fresh) && !m.discardIfCurrent(fresh))
    }
    @Test func queueShortcutClearsSearchAndCountsOnlyOpenWorkForThisAccount() throws {
        let m = CompanionModel(), first = m.account, wallet = m.items[0], atlas = m.items[1]
        #expect(m.pendingCount == 3 && m.myQueueCount == 1)
        m.filterInbox(query:"Noor",show:.done,owner:.urgent)
        m.searchActive = true
        m.toggleMyQueue()
        #expect(m.showingMyQueue && !m.searchActive && m.matches == [wallet])
        m.select(wallet)
        let ticket = try #require(m.proposeAssignment(wallet,to:.sam))
        #expect(m.acceptAssignment(ticket))
        #expect(m.myQueueCount == 0 && m.matches.isEmpty && m.nextRequest == nil)
        #expect(m.current == wallet && m.canUndoAssignment(wallet))
        m.changeAccount(m.profiles[1].id)
        #expect(!m.showingMyQueue && m.myQueueCount == 1 && m.nextRequest == wallet)
        m.changeAccount(first)
        #expect(m.showingMyQueue && m.myQueueCount == 0)
        m.undoAssignment(wallet)
        m.toggleMyQueue()
        #expect(m.team == .everyone && m.matches.count == 3)
        m.select(atlas)
        let mine = try #require(m.proposeAssignment(atlas,to:.me))
        #expect(m.acceptAssignment(mine) && m.myQueueCount == 2)
        m.update("I will review this",for:atlas,owner:first)
        m.preview(atlas)
        let reply = try #require(m.review)
        #expect(m.confirm(reply) && m.myQueueCount == 1)
        m.undo(atlas)
        #expect(m.myQueueCount == 2)
    }
    @Test func nextRequestPrioritisesUrgencyAndRecentVisibleDrafts() throws {
        let m = CompanionModel(), wallet = m.items[0], atlas = m.items[1], beacon = m.items[2]
        for row in [atlas,beacon,atlas] {
            m.select(row)
            m.update("Draft for " + row.project,for:row,owner:m.account)
        }
        m.back()
        #expect(m.draftsHere == [atlas,beacon] && m.nextRequest == wallet)
        m.select(wallet)
        m.update("Show both",for:wallet,owner:m.account)
        m.preview(wallet)
        let save = try #require(m.review)
        #expect(m.confirm(save) && m.nextRequest == atlas)
        m.filterInbox(query:"Codex")
        #expect(m.nextRequest == beacon)
        m.next()
        #expect(m.current == beacon && m.nextRequest == nil)
        m.filterInbox(query:"",show:.done)
        #expect(m.nextRequest == nil)
        m.filterInbox(query:"Daily Notes",show:.all)
        #expect(m.matches.count == 1 && m.nextRequest == nil)
    }
    @Test func resumeDraftPreservesCompatibleFiltersAndRevealsHiddenDrafts() throws {
        let m = CompanionModel(), first = m.account, atlas = m.items[1]
        m.select(atlas)
        m.update("Keep this reply",for:atlas,owner:first)
        m.back()
        m.filterInbox(query:"Sam",show:.all)
        m.showsDrafts = true
        let compatible = m.draftTicket(atlas)
        #expect(m.resumeDraft(compatible))
        #expect(m.filter == "Sam" && m.folder == .all && m.current == atlas && !m.showsDrafts)
        #expect(!m.resumeDraft(compatible))
        m.toggleMyQueue()
        #expect(m.current == nil && !m.matches.contains(atlas))
        m.showsDrafts = true
        #expect(m.resumeDraft(m.draftTicket(atlas)))
        #expect(m.matches.contains(atlas) && m.current == atlas && m.team == .everyone)
        #expect(!m.showsDrafts && m.draft(atlas) == "Keep this reply")
        m.filterInbox(query:"Wallet",show:.done,owner:.urgent)
        #expect(m.resumeDraft(m.draftTicket(atlas)))
        #expect(m.filter.isEmpty && m.folder == .pending && m.team == .everyone)
    }
    @Test func staleDraftRowsCannotReopenOrDiscardAnotherReply() {
        let m = CompanionModel(), first = m.account, wallet = m.items[0]
        #expect(!m.resumeDraft(m.draftTicket(wallet)))
        m.select(wallet)
        m.update("Original",for:wallet,owner:first)
        let old = m.draftTicket(wallet)
        m.update("Changed",for:wallet,owner:first)
        #expect(!m.resumeDraft(old) && !m.discardIfCurrent(old))
        let beforeLock = m.draftTicket(wallet)
        m.clearOverlays()
        #expect(!m.resumeDraft(beforeLock))
        let beforeSwitch = m.draftTicket(wallet)
        m.changeAccount(m.profiles[1].id)
        m.select(wallet)
        m.update("Second account",for:wallet,owner:m.account)
        m.back()
        #expect(!m.resumeDraft(beforeSwitch) && m.current == nil)
        #expect(!m.discardIfCurrent(beforeSwitch) && m.draft(wallet) == "Second account")
        m.changeAccount(first)
        #expect(!m.resumeDraft(beforeSwitch) && m.draft(wallet) == "Changed")
        let fresh = m.draftTicket(wallet)
        #expect(m.discardIfCurrent(fresh) && !m.resumeDraft(fresh))
    }
    @Test func oversizedPastePreservesPreviousDraft() {
        let m = CompanionModel(), row = m.items[0]
        m.select(row)
        m.update("Keep this line",for:row,owner:m.account)
        m.update(String(repeating:"💡",count:2700),for:row,owner:m.account)
        #expect(m.draft(row) == "Keep this line")
        #expect(m.lastAction != nil && m.review == nil)
    }
    @Test func rejectedPasteNeedsAChoiceEvenAfterSwitching() throws {
        let m = CompanionModel(), row = m.items[0], first = m.account, second = m.profiles[1].id
        m.select(row)
        m.update("Original",for:row,owner:first)
        m.preview(row)
        let original = try #require(m.review)
        m.update(String(repeating:"x",count:8193),for:row,owner:first)
        #expect(!m.confirm(original) && m.rejectedPaste(row) && m.problem(row) != nil)
        m.preview(row)
        #expect(m.review == nil)
        m.changeAccount(second)
        m.select(row)
        #expect(!m.rejectedPaste(row))
        m.update("Second account",for:row,owner:second)
        m.changeAccount(first)
        m.keepDraft(row,owner:second)
        #expect(m.rejectedPaste(row) && m.draft(row) == "Original")
        m.keepDraft(row,owner:first)
        m.preview(row)
        #expect(m.review?.text == "Original" && !m.confirm(original))
        m.update(String(repeating:"x",count:8193),for:row,owner:first)
        m.update("Changed",for:row,owner:first)
        #expect(!m.rejectedPaste(row) && m.problem(row) == nil)
    }
    @Test func resigningKeyboardMayCommitTheSameTextTwice() throws {
        let m = CompanionModel(), row = m.items[0], owner = m.account
        m.select(row)
        m.update("Keep my wording",for:row,owner:owner)
        m.choose(row.choices[1],for:row,owner:owner)
        let choice = try #require(m.choiceReview)
        m.update("Keep my wording",for:row,owner:owner)
        #expect(m.choiceReview == choice)
        m.choiceReview = nil
        m.preview(row)
        let preview = try #require(m.review)
        m.update("Keep my wording",for:row,owner:owner)
        #expect(m.review == preview && m.draft(row) == "Keep my wording")
        m.update("An actual change",for:row,owner:owner)
        #expect(m.review == nil && !m.confirm(preview))
    }

    @Test func typedReplyRequiresExplicitReplacement() throws {
        let m = CompanionModel(), row = m.items[0], first = m.account
        m.select(row)
        let suggested = row.choices[0]
        m.choose(suggested,for:row,owner:first)
        #expect(m.draft(row) == suggested && m.choiceReview == nil)
        m.update("My words",for:row,owner:first)
        m.choose("Unknown",for:row,owner:first)
        #expect(m.choiceReview == nil)
        m.choose(suggested,for:row,owner:first)
        let proposal = try #require(m.choiceReview)
        #expect(m.draft(row) == "My words")
        m.clearOverlays()
        #expect(!m.acceptChoice(proposal))
        m.choose(suggested,for:row,owner:first)
        let switched = try #require(m.choiceReview)
        m.changeAccount(m.profiles[1].id)
        m.select(row)
        m.choose(suggested,for:row,owner:first)
        #expect(!m.acceptChoice(switched) && m.draft(row).isEmpty)
        m.changeAccount(first)
        #expect(!m.acceptChoice(switched) && m.draft(row) == "My words")
        m.choose(suggested,for:row,owner:first)
        let edited = try #require(m.choiceReview)
        m.update("Still editing",for:row,owner:first)
        #expect(!m.acceptChoice(edited) && m.draft(row) == "Still editing")
        m.choose(suggested,for:row,owner:first)
        let current = try #require(m.choiceReview)
        #expect(m.acceptChoice(current))
        #expect(!m.acceptChoice(current) && m.draft(row) == suggested)
        #expect(m.answer(row) == nil && m.review == nil)
    }
    @Test func overLimitTextCanBeEditedWithoutLoss() {
        let m = CompanionModel(), row = m.items[0]
        m.select(row)
        let long = String(repeating:"word ",count:300) + "saved end"
        m.update(long,for:row,owner:m.account)
        #expect(m.draft(row) == long)
        m.preview(row)
        #expect(m.review == nil)
        m.update("Short enough",for:row,owner:m.account)
        m.preview(row)
        #expect(m.review?.text == "Short enough")
    }
    @Test func matchByPersonAndMoveWithinFilter() {
        let m = CompanionModel()
        m.filter = "Sam"
        #expect(m.matches.map(\.id) == ["atlas"])
        m.filter = "codex"
        m.select(m.items[0]);m.next()
        #expect(m.current?.id == "beacon")
        m.team = .urgent
        #expect(m.matches.map(\.id) == ["wallet"])
        m.select(m.items[0]);m.next()
        #expect(m.current == nil)
    }
    @Test func explicitFiltersDismissUnrelatedDetailAndKeepDrafts() throws {
        let m = CompanionModel(), wallet = m.items[0]
        m.select(wallet)
        m.update("Keep this",for:wallet,owner:m.account)
        m.preview(wallet)
        let previous = try #require(m.review)
        m.searchActive = true
        m.filterInbox(query:"Atlas")
        #expect(m.current == nil && m.matches.map(\.id) == ["atlas"] && m.searchActive)
        #expect(!m.confirm(previous))
        m.filterInbox(query:"")
        m.select(wallet)
        #expect(m.draft(wallet) == "Keep this")
        m.filterInbox(owner:.mine)
        let handoff = try #require(m.proposeAssignment(wallet,to:.noor))
        #expect(m.acceptAssignment(handoff))
        #expect(m.current == wallet && m.canUndoAssignment(wallet))
        m.filterInbox(show:.done)
        #expect(m.current == nil)
        m.filterInbox(query:String(repeating:"x",count:400))
        #expect(m.filter.count == 120)
    }
    @Test func neverReviewRecoveryWordsOrControlText() {
        let m = CompanionModel(), row = m.items[1]
        m.select(row)
        for value in ["one two three four five six seven eight nine ten eleven twelve","0x"+String(repeating:"a",count:64),"one\u{7f}two","Bearer not-a-real-credential","login code: 123456","verification code 123456","login code 454545"] {
            m.update(value,for:row,owner:m.account)
            m.preview(row)
            #expect(m.review == nil)
        }
    }
}
