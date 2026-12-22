import Foundation
import Testing
@testable import DemoModel

@Suite("Export selected project names only")
struct ProjectTransferTests {
    @Test func aListContainsOnlyChosenTitlesInSourceOrder() throws {
        #expect(throws:ShortcutProblem.location) {
            try ProjectLink(label:"Wallet",folder:"/Users/example/Private/Local")
        }
        let previous = UUID()
        let items = [
            try ProjectLink(label:"Wallet",folder:"/Users/example/Projects/Local"),
            try ProjectLink(label:"Not chosen",folder:"/Users/example/Inbox"),
            try ProjectLink(label:"Mobile QA",thread:previous)
        ]
        let list = ProjectTransfer(items:items,samples:false)
        let export = try list.review([2,0])
        #expect(export.names == ["Wallet","Mobile QA"])
        #expect(export.text == "Wallet\nMobile QA")
        #expect(export.code == "[AgentHub projects 1]\nWallet\nMobile QA")
        #expect(!export.text.contains("example") && !export.text.contains(previous.uuidString))
        #expect(!export.text.contains("Not chosen"))
        #expect(list.matches(items,samples:false))
        #expect(!list.matches(items,samples:true))
        #expect(!list.matches(Array(items.reversed()),samples:false))
        #expect(!list.matches(Array(items.dropLast()),samples:false))
        #expect(list.accepts(export,selection:[0,2]))
        #expect(!list.accepts(export,selection:[0]))
        let later = ProjectTransfer(items:items,samples:false)
        #expect(!later.accepts(export,selection:[0,2]))
    }

    @Test func invalidNamesAndBadSelectionsAreAtomic() throws {
        let labels = ["Valid","private@example.org","Quick draft","Valid 2","bad:link","file.csv"]
        let list = try ProjectTransfer(items:labels.map { try ProjectLink(label:$0,thread:UUID()) },samples:true)
        #expect(list.allowed == [0,3,5])
        #expect(throws:ProjectTransfer.Issue.empty) { try list.review([]) }
        #expect(throws:ProjectTransfer.Issue.selection) { try list.review([0,9]) }
        #expect(throws:ProjectTransfer.Issue.selection) { try list.review([-1]) }
        #expect(throws:ProjectTransfer.Issue.selection) { try list.review([0,1]) }
        #expect(try list.review([0,3]).text == "Valid\nValid 2")
        let normal = try ProjectTransfer(items:["Café","Cafe"].map { try ProjectLink(label:$0,thread:UUID()) },samples:false)
        #expect(throws:ProjectTransfer.Issue.names) { try normal.review([0,1]) }
    }

    @Test func largeExportsNeedAnotherCodeAndNeverTruncate() throws {
        let items = try (0..<34).map { index in
            try ProjectLink(label:"Product for a local team \(index)",thread:UUID())
        }
        let list = ProjectTransfer(items:items,samples:false)
        #expect(throws:ProjectTransfer.Issue.limit) { try list.review(Set(0..<33)) }
        let export = try list.review(Set(0..<32))
        #expect(export.code == nil)
        #expect(export.names.count == 32)
        #expect(export.text.split(separator:"\n").last == "Product for a local team 31")
    }
}
