import Foundation
import Testing
import RequestCore
@testable import MobileUI

@MainActor @Suite("Local project requests")
struct ProjectDraftTests {
    @Test func homeOpensBlankProjectsAndSearchesVisibleNamesOnly() throws {
        let model = CompanionModel()
        #expect(model.showsProjectHome && model.projectRows.isEmpty)
        model.startRequest(addingProjects:true)
        let form = try #require(model.requestWindow)
        #expect(form.addingProjects)
        let plan = try form.plan("Books\nTravel UI\nCafé Notes",as:.add)
        #expect(form.apply(plan))
        model.requestWindow = nil
        #expect(model.projectRows.count == 3 && model.requestRows.isEmpty)
        let project = try #require(model.matchingProjects("NOTES cafe").first)
        #expect(!project.hasText && project.title == "Café Notes")
        model.startRequest(project:project.id)
        let empty = try #require(model.requestWindow)
        #expect(!empty.addingProjects && empty.active.id == project.id)
        empty.pad.update("Check the holiday calendar")
        model.requestWindow = nil
        #expect(model.matchingProjects("holiday").isEmpty)
        #expect(model.draftTotal == 1 && model.requestRows.first?.id == project.id)
        model.privacy = true
        #expect(model.matchingProjects("cafe").isEmpty)
        #expect(model.matchingProjects("3").map(\.title) == ["Project 3"])
        model.startRequest(addingProjects:true)
        #expect(model.requestWindow == nil)
        model.startRequest(project:project.id)
        #expect(model.requestWindow?.active.title == "Project 3")
        let original = model.account
        model.changeAccount(model.profiles[1].id)
        #expect(model.projectRows.isEmpty && model.requestWindow == nil)
        model.startRequest(project:project.id)
        #expect(model.requestWindow == nil)
        model.changeAccount(original)
        #expect(model.projectRows.count == 3 && model.draftTotal == 1)
        model.privacy = false
        model.startRequest(project:project.id)
        #expect(model.requestPad?.draft.detail == "Check the holiday calendar")
    }

    @Test func cancelledHomeFormAndResumingPracticeAreIsolated() throws {
        let model = CompanionModel()
        model.startRequest()
        model.requestPad?.update("Keep this quick draft")
        model.requestWindow = nil
        #expect(model.projectRows.map(\.title) == ["Quick draft"])
        model.startRequest(addingProjects:true)
        let form = try #require(model.requestWindow)
        let old = try form.plan("Garden",as:.add)
        model.clearOverlays()
        #expect(!form.apply(old))
        #expect(model.projectRows.count == 1 && model.projectRows.first?.isQuick == true)
        let example = try #require(model.matches.first)
        model.select(example)
        #expect(!model.showsProjectHome)
        model.openProjectHome()
        #expect(model.current == nil && model.showsProjectHome)
        #expect(model.requestRows.count == 1)
    }

    @Test func aScanDoesNotWriteAnythingUntilASeparateReview() throws {
        let model = CompanionModel()
        model.startRequest(addingProjects:true)
        let form = try #require(model.requestWindow)
        let scan = try #require(form.beginScan(from:form.pad.id))
        #expect(form.beginScan(from:form.pad.id) == nil)
        let payload = try #require(ProjectNames.code(for:["Wallet","Café","ملاحظات"]))
        let input = try form.readScan(payload,from:scan)
        #expect(input == "Wallet\nCafé\nملاحظات" && form.rows.count == 1)
        #expect(throws:ProjectNames.Issue.stale) { try form.readScan(payload,from:scan) }
        let plan = try form.plan(input,as:.add)
        #expect(form.apply(plan) && form.rows.count == 4)
        let second = try #require(form.beginScan(from:form.pad.id))
        #expect(throws:ProjectNames.Issue.duplicate(1)) { try form.readScan(payload,from:second) }
        #expect(form.rows.count == 4)
        let other = try #require(form.beginScan(from:form.pad.id))
        #expect(throws:ProjectNames.Issue.invalidCode) { try form.readScan("https://example.org/login",from:other) }
        #expect(form.rows.count == 4)
    }

    @Test func cancelledAndOutOfOrderScansFailClosed() throws {
        let model = CompanionModel()
        model.startRequest()
        let form = try #require(model.requestWindow)
        let first = try #require(form.beginScan(from:form.pad.id))
        let payload = try #require(ProjectNames.code(for:["Wallet"]))
        form.cancelScan(first)
        let second = try #require(form.beginScan(from:form.pad.id))
        form.cancelScan(first)
        #expect(throws:ProjectNames.Issue.stale) { try form.readScan(payload,from:first) }
        #expect(form.mayScan(second))
        form.pad.update("Something changed")
        #expect(!form.mayScan(second))
        #expect(throws:ProjectNames.Issue.stale) { try form.readScan(payload,from:second) }
        form.cancelScan(second)
        let third = try #require(form.beginScan(from:form.pad.id))
        let plan = try form.plan("Other",as:.add)
        #expect(form.apply(plan))
        #expect(!form.mayScan(third))
        let fourth = try #require(form.beginScan(from:form.pad.id))
        model.changeAccount(model.profiles[1].id)
        #expect(!form.mayScan(fourth))
        #expect(throws:ProjectNames.Issue.stale) { try form.readScan(payload,from:fourth) }
        model.privacy = true
        model.startRequest()
        let masked = try #require(model.requestWindow)
        #expect(masked.beginScan(from:masked.pad.id) == nil)
        model.privacy = false
        #expect(masked.closed)
        model.startRequest()
        let unlocked = try #require(model.requestWindow)
        let active = try #require(unlocked.beginScan(from:unlocked.pad.id))
        model.clearOverlays()
        #expect(!unlocked.mayScan(active))
        #expect(model.projectRows.isEmpty)
    }

    @Test func listIsReviewedInOrderAndAtomic() throws {
        let model = CompanionModel()
        model.startRequest()
        let window = try #require(model.requestWindow)
        let original = window.pad
        original.update("Keep my original text")
        #expect(throws:ProjectNames.Issue.duplicate(3)) {
            try window.plan("Cafe\u{301} \n\n CAFe ",as:.add)
        }
        #expect(throws:ProjectNames.Issue.invalid(2)) {
            try window.plan("Weather\n/Users/example/Private",as:.add)
        }
        #expect(throws:ProjectNames.Issue.limit(32)) {
            try window.plan((1...33).map{"Product \($0)"}.joined(separator:"\n"),as:.add)
        }
        #expect(window.rows.count == 1 && window.pad === original)
        let plan = try window.plan("  Café  Notes\r\n\nمحفظة\t\nClient iOS",as:.add)
        #expect(plan.names == ["Café Notes","محفظة","Client iOS"])
        #expect(window.apply(plan))
        #expect(!window.apply(plan))
        #expect(window.rows.map(\.title) == ["Quick draft","Café Notes","محفظة","Client iOS"])
        #expect(window.active.title == "Café Notes" && window.pad.draft.detail.isEmpty)
        #expect(window.matching("NOTES cafe").map(\.id) == [window.active.id])
        #expect(window.select(window.rows[0].id,from:window.pad.id))
        #expect(window.pad.draft.detail == "Keep my original text")
        #expect(throws:ProjectNames.Issue.duplicate(2)) {
            try window.plan("New\ncafe notes",as:.add)
        }
        #expect(window.rows.count == 4)
    }

    @Test func avoidSecretsPathsAndHiddenInput() {
        for bad in ["OTP 123456","sign-in code 1234","https://example.net","user@example.org","/tmp",
                    "../Travel","~/.hidden","C:\\Work","notes\u{202E}txt","secret","123456","Quick draft",
                    "one two red sun fly day cow den fog sky eel bus","one\ntwo\nred\nsun\nfly\nday\ncow\nden\nfog\nsky\neel\nbus",
                    "ghp_" + String(repeating:"Z",count:44),String(repeating:"a",count:101),
                    String(repeating:"A\u{0301}",count:10_000),String(repeating:"\n",count:500)+"A"] {
            #expect(throws:ProjectNames.Issue.self) { try ProjectNames.propose(bad,existing:[]) }
        }
        #expect(throws:ProjectNames.Issue.empty) { try ProjectNames.propose("  \n \r\n ",existing:[]) }
    }

    @Test func duplicateNamesInTwoAccountsRemainSeparate() throws {
        let model = CompanionModel()
        let (a,b) = (model.account,model.profiles[1].id)
        model.startRequest()
        let window = try #require(model.requestWindow)
        let add = try window.plan("Wallet\nNews",as:.add)
        #expect(window.apply(add))
        let first = window.active.id
        window.pad.update("Review the colour")
        window.pad.choose(.review)
        model.changeAccount(b)
        #expect(window.closed && model.requestWindow == nil && model.draftTotal == 0)
        model.startRequest()
        let other = try #require(model.requestWindow)
        #expect(other.rows.count == 1)
        let next = try other.plan("Wallet",as:.add)
        #expect(other.apply(next))
        #expect(other.active.id != first && other.pad.draft.detail == "")
        #expect(!other.select(first,from:other.pad.id))
        other.pad.update("Explain login")
        model.changeAccount(a)
        model.startRequest()
        let restored = try #require(model.requestWindow)
        #expect(restored.active.id == first && restored.pad.draft.intent == .review)
        #expect(restored.pad.draft.detail == "Review the colour")
        model.changeAccount(b)
        model.startRequest()
        #expect(model.requestPad?.draft.detail == "Explain login")
        #expect(model.requestPad?.draft.intent == .ask)
    }

    @Test func projectSwitchCancelsStaleButtonsEvenIfYouSwitchBack() throws {
        let model = CompanionModel()
        model.startRequest()
        let window = try #require(model.requestWindow)
        let batch = try window.plan("Wallet\nCafe",as:.add)
        #expect(window.apply(batch))
        let first = window.pad
        first.update("Explain this control")
        let rename = try window.plan("Wallet 2",as:.rename)
        first.preview()
        let ticket = try #require(first.review)
        #expect(!ticket.text.contains("Wallet"))
        #expect(window.select(window.rows[2].id,from:first.id))
        #expect(first.closed && first.review == nil)
        #expect(!window.select(window.rows[1].id,from:first.id))
        #expect(window.select(window.rows[1].id,from:window.pad.id))
        #expect(!window.apply(rename))
        #expect(window.pad.draft.detail == first.draft.detail && window.pad.review == nil)
        window.pad.preview()
        #expect(!window.pad.copy(ticket,account:model.account) { _ in Issue.record("stale copy"); return true })
        model.clearOverlays()
        #expect(!window.select(window.rows[2].id,from:window.pad.id))
        #expect(!window.apply(rename))
        #expect(window.closed && window.pad.closed)
    }

    @Test func attachingQuickDraftAndRenameRetainTextAndIntent() throws {
        let model = CompanionModel()
        model.startRequest()
        let window = try #require(model.requestWindow)
        let quick = window.active.id
        window.pad.update("Explain the totals")
        window.pad.choose(.suggest)
        #expect(throws:ProjectNames.Issue.one) { try window.plan("A\nB",as:.nameQuick) }
        let attach = try window.plan("Money",as:.nameQuick)
        #expect(window.apply(attach))
        #expect(window.active.id != quick && window.pad.draft.detail == "Explain the totals")
        let project = window.active.id
        let rename = try window.plan("Wallet",as:.rename)
        #expect(window.apply(rename))
        #expect(window.active.id == project && window.active.title == "Wallet")
        #expect(window.pad.draft.intent == .suggest && window.pad.draft.detail == "Explain the totals")
        #expect(window.select(quick,from:window.pad.id))
        #expect(window.pad.draft == RequestDraft())
        model.requestWindow = nil
        #expect(model.draftTotal == 1 && model.requestRows.first?.id == project)
    }

    @Test func trayResumesExactDraftAndMaskDoesNotLeakItsName() throws {
        let model = CompanionModel()
        let owner = model.account
        model.startRequest()
        let w = try #require(model.requestWindow)
        let plan = try w.plan("Wallet\nGame",as:.add)
        #expect(w.apply(plan))
        w.pad.update("Check totals")
        let wallet = w.active.id
        #expect(w.select(w.rows[2].id,from:w.pad.id))
        w.pad.update("Try the next level")
        model.requestWindow = nil
        #expect(model.draftTotal == 2 && model.requestRows.map(\.title) == ["Game","Wallet"])
        model.privacy = true
        #expect(model.requestRows.map(\.title) == ["Project 2","Project 1"])
        model.showsDrafts = true
        model.resumeRequest(owner:owner,project:UUID())
        #expect(model.showsDrafts)
        model.resumeRequest(owner:owner,project:wallet)
        model.draftsDismissed()
        let restored = try #require(model.requestWindow)
        #expect(restored.pad.draft.detail == "Check totals" && restored.active.id == wallet)
        #expect(restored.matching("Wallet").isEmpty && restored.matching("Project 1").count == 1)
        #expect(throws:ProjectNames.Issue.masked) { try restored.plan("Private",as:.add) }
        restored.pad.clear()
        model.requestWindow = nil
        #expect(model.requestRows.map(\.title) == ["Project 2"])
        model.showsDrafts = true
        model.resumeRequest(owner:owner,project:model.requestRows[0].id)
        model.clearOverlays()
        model.draftsDismissed()
        #expect(model.requestWindow == nil)
    }

    @Test func projectCodesAreBoundedPlainTextAndRechecked() throws {
        let names = ["Wallet Studio","Café","ملاحظات العميل","Code 2"]
        let text = try #require(ProjectNames.code(for:names))
        #expect(text == "[AgentHub projects 1]\n" + names.joined(separator:"\n"))
        #expect(try ProjectNames.propose(text,existing:[]) == names)
        #expect(try ProjectNames.readCode(text,existing:[]) == names)
        #expect(throws:ProjectNames.Issue.duplicate(2)) {
            try ProjectNames.readCode(text,existing:["Cafe"])
        }
        for data in ["https://example.org","Wallet","[AgentHub projects 2]\nWallet",text+"\n",
                     text+"\nOTP 123456",text+"\n../Private",text+"\nWallet Studio",
                     text+"\n" + String(repeating:"m",count:513)] {
            #expect(throws:ProjectNames.Issue.self) { try ProjectNames.readCode(data,existing:[]) }
        }
        #expect(ProjectNames.code(for:["One\nTwo"]) == nil)
        #expect(ProjectNames.code(for:["Name","name"]) == nil)
        #expect(ProjectNames.code(for:["Name","/private/Project"]) == nil)
        #expect(ProjectNames.code(for:[]) == nil)
    }

    @Test func refuseAnOldRenameAndOnlyRemoveAnEmptyProject() throws {
        let model = CompanionModel()
        model.startRequest()
        let window = try #require(model.requestWindow)
        let list = try window.plan("Mobile\nDesign",as:.add)
        #expect(window.apply(list))
        let first = window.pad
        first.update("Keep the old summary.")
        let rename = try window.plan("Mobile UI",as:.rename)
        first.update("The review moved.")
        first.update("Keep the old summary.")
        #expect(!window.apply(rename))
        #expect(!window.removeEmpty(from:first.id))
        let other = window.rows[2].id
        #expect(window.select(other,from:first.id))
        #expect(!window.removeEmpty(from:first.id))
        #expect(window.removeEmpty(from:window.pad.id))
        #expect(window.active.isQuick && !window.removeEmpty(from:window.pad.id))
        #expect(window.rows.count == 2 && window.rows[1].hasText)
        #expect(!window.select(other,from:window.pad.id))
    }
}
