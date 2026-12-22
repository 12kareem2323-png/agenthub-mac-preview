import Foundation
import Testing
import RequestCore
@testable import MobileUI

@MainActor @Suite("On-device request review")
struct RequestPadTests {
    @Test func batchErrorsNameTheLineAndLeaveEveryAccountAlone() throws {
        let model = CompanionModel()
        let original = model.profiles
        #expect(throws:CompanionModel.LabelIssue.duplicate(3)) {
            try model.proposedLabels("Team\n\nstudy")
        }
        #expect(throws:CompanionModel.LabelIssue.invalid(2)) {
            try model.proposedLabels("Work\nwrong/name")
        }
        #expect(throws:CompanionModel.LabelIssue.privateText) {
            try model.proposedLabels("Team\notp 123456")
        }
        #expect(!model.addLabels("Team\notp 123456"))
        #expect(model.profiles == original && model.account == original[0].id)
        #expect(try model.proposedLabels("Tools\n  Brand Lab") == ["Tools","Brand Lab"])
    }

    @Test func searchUsesOnlyTheVisibleLabel() {
        let model = CompanionModel()
        #expect(model.addLabels("Werk\nDesign Team\nCafé Notes\nGames\nKitchen"))
        #expect(model.profiles(matching:"notes   cafe").map(\.name) == ["Café Notes"])
        #expect(model.profiles(matching:"TEAM des").map(\.name) == ["Design Team"])
        model.privacy = true
        #expect(model.profiles(matching:"design").isEmpty)
        #expect(model.profiles(matching:"Team").isEmpty)
        #expect(model.profiles(matching:"4").map(\.id) == [model.profiles[3].id])
        #expect(model.profiles(matching:" ").count == 7)
    }

    @Test func trayOpensOnlyTheActiveRequestAndNeverAfterLock() throws {
        let model = CompanionModel(), owner = model.account
        model.startRequest()
        model.requestPad?.update("Check the project layout")
        model.requestWindow = nil
        #expect(model.draftTotal == 1)
        model.showsDrafts = true
        model.resumeRequest(owner:model.profiles[1].id)
        #expect(model.showsDrafts && model.requestPad == nil)
        model.resumeRequest(owner:owner)
        #expect(!model.showsDrafts && model.requestPad == nil)
        model.clearOverlays()
        model.draftsDismissed()
        #expect(model.requestPad == nil)
        model.showsDrafts = true
        model.resumeRequest(owner:owner)
        model.changeAccount(model.profiles[1].id)
        model.changeAccount(owner)
        model.draftsDismissed()
        #expect(model.requestPad == nil)
        model.showsDrafts = true
        model.resumeRequest(owner:owner)
        model.draftsDismissed()
        let pad = try #require(model.requestPad)
        #expect(pad.draft.detail == "Check the project layout")
        #expect(pad.review == nil)
        model.requestWindow = nil
        model.draftsDismissed()
        #expect(model.requestPad == nil)
    }

    @Test func labelsAndPracticeRepliesAreIndependent() throws {
        let model = CompanionModel(), personal = model.account, study = model.profiles[1].id
        let item = model.items[0]
        model.select(item)
        model.update("Show the total first",for:item,owner:personal)
        model.startRequest()
        let one = try #require(model.requestPad)
        one.choose(.review)
        one.update("Explain why the rows move.")
        one.preview()
        let old = try #require(one.review)
        model.changeAccount(study)
        #expect(model.requestPad == nil && one.closed && one.review == nil)
        #expect(!model.hasRequest)
        model.startRequest()
        let two = try #require(model.requestPad)
        #expect(two.draft == RequestDraft())
        two.update("Explain the new layout.")
        model.changeAccount(personal)
        #expect(model.hasRequest)
        #expect(model.draft(item) == "Show the total first")
        model.startRequest()
        let reopened = try #require(model.requestPad)
        #expect(reopened.draft == RequestDraft(intent:.review,detail:"Explain why the rows move."))
        one.update("Old binding")
        one.preview()
        #expect(one.review == nil)
        reopened.preview()
        #expect(!reopened.copy(old,account:personal) { _ in Issue.record("Old ticket copied"); return true })
        #expect(!one.copy(old,account:personal) { _ in Issue.record("Closed sheet copied"); return true })
        reopened.clear()
        model.requestWindow = nil
        #expect(!model.hasRequest)
        model.changeAccount(study)
        model.startRequest()
        #expect(model.requestPad?.draft.detail == "Explain the new layout.")
    }

    @Test func lockAndInteractiveDismissalAlwaysRevokeReview() throws {
        let model = CompanionModel()
        for lock in [false,true] {
            model.startRequest()
            let pad = try #require(model.requestPad)
            pad.update("Explain the queue")
            pad.preview()
            let ticket = try #require(pad.review)
            if lock { model.clearOverlays() } else { model.requestWindow = nil }
            #expect(pad.closed && pad.review == nil)
            #expect(!pad.copy(ticket,account:pad.owner) { _ in Issue.record("Inactive write"); return true })
            model.startRequest()
            #expect(model.requestPad?.draft.detail == "Explain the queue")
            #expect(model.requestPad?.review == nil)
            model.requestWindow = nil
        }
    }

    @Test func reviewIsBoundToTheExactTextAndOneWrite() throws {
        for intent in RequestIntent.allCases {
            let pad = RequestPad(owner:UUID(),draft:RequestDraft())
            pad.update("   \n ")
            pad.preview()
            #expect(pad.review == nil && !pad.ready)
            pad.choose(intent)
            pad.update("   Explain the new menu.  ")
            pad.preview()
            let old = try #require(pad.review)
            #expect(old.text == "Explain the new menu.\n\n" + intent.prompt)
            pad.edit()
            pad.preview()
            let confirmed = try #require(pad.review)
            var clipboard = [String]()
            #expect(!pad.copy(old,account:pad.owner) { clipboard.append($0); return true })
            #expect(!pad.copy(confirmed,account:UUID()) { clipboard.append($0); return true })
            #expect(pad.copy(confirmed,account:pad.owner) { clipboard.append($0); return true })
            #expect(!pad.copy(confirmed,account:pad.owner) { clipboard.append($0); return true })
            #expect(clipboard == [confirmed.text])
            #expect(pad.copied && pad.review == nil)
        }
    }

    @Test func failedCopyKeepsTextAndRequiresFreshReview() throws {
        let pad = RequestPad(owner:UUID(),draft:RequestDraft())
        pad.update("Review these edits")
        pad.preview()
        let ticket = try #require(pad.review)
        #expect(!pad.copy(ticket,account:pad.owner) { _ in false })
        #expect(pad.failed && !pad.copied && pad.review == nil && pad.draft.detail == "Review these edits")
        #expect(!pad.copy(ticket,account:pad.owner) { _ in Issue.record("Retried silently"); return true })
        pad.preview()
        #expect(pad.review != nil && pad.review != ticket)
    }

    @Test func unsafeOrLongPasteCannotReplaceGoodWork() {
        let pad = RequestPad(owner:UUID(),draft:RequestDraft())
        pad.update("Keep the colours readable.")
        for attempt in ["password: example", "otp 123456", "sample\u{202E}text", "token=value",
                        String(repeating:"p",count:1001),String(repeating:"a",count:9000),
                        String(repeating:"a\u{301}",count:3_000),String(repeating:"0",count:64),
                        "first next good slow cold long down view fast last wide high"] {
            pad.update(attempt)
            #expect(pad.rejection != nil && pad.draft.detail == "Keep the colours readable.")
            pad.choose(.change)
            pad.preview()
            #expect(pad.review == nil && !pad.ready)
            pad.keepPrevious()
            #expect(pad.ready)
        }
        pad.update(String(repeating:"p",count:1_000))
        pad.preview()
        #expect(pad.review != nil)
        pad.clear()
        #expect(pad.review == nil && pad.draft == RequestDraft() && !pad.ready)
    }
}
