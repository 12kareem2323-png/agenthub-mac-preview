import Foundation
import Testing
@testable import MobileUI

@Suite("Companion inbox")
@MainActor struct CompanionTests {
    @Test func checkBeforeReplyAndUndo() throws {
        let model = CompanionModel()
        let row = model.items[0]
        model.select(row)
        #expect(model.pendingCount == 3)
        model.preview(row)
        #expect(model.review == nil)
        model.update(row.choices[0],for:row,owner:model.account)
        model.preview(row)
        let first = try #require(model.review)
        model.update("A new choice",for:row,owner:model.account)
        #expect(!model.confirm(first))
        model.preview(row)
        let second = try #require(model.review)
        #expect(model.confirm(second))
        #expect(!model.confirm(second))
        #expect(model.answer(row) == "A new choice" && model.pendingCount == 2)
        model.undo(row)
        #expect(model.draft(row) == "A new choice" && model.answer(row) == nil)
        #expect(model.pendingCount == 3)
    }
    @Test func profileChangeInvalidatesReview() throws {
        let model = CompanionModel()
        let account = model.account
        let item = model.items[0]
        model.select(item)
        model.update("Only here",for:item,owner:account)
        model.preview(item)
        let first = try #require(model.review)
        model.changeAccount(model.profiles[1].id)
        model.update("Old keyboard",for:item,owner:account)
        #expect(model.draft(item).isEmpty && !model.confirm(first))
        #expect(model.draftsHere.isEmpty)
        model.changeAccount(account)
        #expect(!model.confirm(first) && model.draft(item) == "Only here")
        model.next()
        #expect(model.current?.id != item.id)
        model.update("Hidden change",for:item,owner:account)
        #expect(model.draft(item) == "Only here")
    }
    @Test func localFilteringAndLabels() {
        let model = CompanionModel()
        model.filter = "wallet codex"
        #expect(model.matches.map(\.id) == ["wallet"])
        model.filter = ""
        for label in ["fake@example.org","token value","sk-abc","Personal","","Hi\u{202e}there",String(repeating:"S",count:150)] {
            #expect(!model.addLabel(label))
        }
        #expect(model.addLabel("Engineering"))
        #expect(model.accountTitle == "Engineering")
        model.privacy = true
        #expect(model.accountTitle == "Account 3")
        model.folder = .done
        #expect(model.matches.isEmpty)
        model.folder = .all
        #expect(model.matches.count == 4)
    }
    @Test func rejectSecretsAndStaleEdits() {
        let model = CompanionModel()
        let item = model.items[1]
        model.select(item)
        for value in ["password: invalid","abc\u{200b}def","sk-fixture567890","Bearer mock",String(repeating:"a",count:1002),"    "] {
            model.update(value,for:item,owner:model.account)
            model.preview(item)
            #expect(model.review == nil)
        }
        model.discard(item)
        #expect(model.draftsHere.isEmpty)
        model.select(model.items[3])
        model.update("Cannot respond",for:model.items[3],owner:model.account)
        #expect(model.draftsHere.isEmpty)
    }
}
