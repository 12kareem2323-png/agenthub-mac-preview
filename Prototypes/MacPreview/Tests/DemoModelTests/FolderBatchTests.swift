import Foundation
import Testing
@testable import DemoModel

@Suite("Review Finder paths without opening the folders")
struct FolderBatchTests {
    private func saved(_ folder:String = "/Users/example/Projects/Nook") async throws -> ShortcutSnapshot {
        let list = ShortcutVault(testDirectory:URL.temporaryDirectory.appending(path:UUID().uuidString))
        let existing = try ProjectLink(label:"Portfolio",folder:folder)
        return try await list.approve(.init(before:.empty,after:[existing]))
    }

    @Test func copyFromFinderKeepsPathAndOrder() throws {
        let paths = (1...20).map { "/Users/example/Design projects/Study \($0)" }
        let batch = try FolderBatch(text:paths.joined(separator:"\r\n")+"\r\n",before:.empty)
        #expect(batch.rows.map(\.folder) == paths)
        #expect(batch.rows.first?.name == "Study 1")
        #expect(batch.omissions.isEmpty)
        let choice = try batch.plan(selecting:[20,1,3],names:[3:"Prototype"])
        #expect(choice.additions.map(\.label) == ["Study 1","Prototype","Study 20"])
        #expect(choice.after.count == 3)
        #expect(choice.before == .empty)
    }

    @Test func duplicateFoldersAndNamesAreDifferentProblems() async throws {
        let base = try await saved("/Users/example/Projects/Café")
        let text = "/Users/example/Projects/Cafe\u{301}\n/Users/example/Work/Portfolio\n/Users/example/Home/Portfolio\n/Users/example/Home/Portfolio"
        let batch = try FolderBatch(text:text,before:base)
        #expect(batch.omissions.map(\.line) == [1,4])
        #expect(batch.omissions.map(\.reason) == [.saved,.repeated])
        #expect(batch.rows.map(\.name) == ["Portfolio 2","Portfolio 3"])
        #expect(throws:ShortcutProblem.name) { try batch.plan(selecting:[2,3],names:[3:"portFOLIO 2"]) }
        #expect(throws:ShortcutProblem.name) { try batch.plan(selecting:[2],names:[2:"portfolio"]) }
        let change = try batch.plan(selecting:[2],names:[2:"Personal",3:"/invalid"])
        #expect(change.after.map(\.label) == ["Portfolio","Personal"])
    }

    @Test func omissionsAreVisibleAndNoInputIsExecuted() throws {
        let paste = """
        /Users/example
        /Users/example/Library/CloudStorage/OneDrive-Office/Client A
        not a path
        /Users/example/.ssh
        /Users/example/Projects/Art & craft
        /Users/example/Projects/Fake\u{202e}name
        /Users/example/Projects/Trailing\u{20}
        """
        let batch = try FolderBatch(text:paste,before:.empty)
        #expect(batch.rows.map(\.line) == [2,5,7])
        #expect(batch.omissions.map(\.line) == [1,3,4,6])
        #expect(batch.rows.last?.folder.hasSuffix(" ") == true)
        let plan = try batch.plan(selecting:[2,5],names:[:])
        #expect(plan.after.first?.provider == "OneDrive")
        #expect(plan.after.last?.label == "Art & craft")
        #expect(plan.after.allSatisfy { $0.thread == nil })
    }

    @Test func rejectedInputCannotConfirmAnOldSelection() throws {
        #expect(throws:FolderBatch.Problem.empty) { try FolderBatch(text:"  \n\n",before:.empty) }
        #expect(throws:FolderBatch.Problem.large) { try FolderBatch(text:String(repeating:"a",count:65_537),before:.empty) }
        #expect(throws:FolderBatch.Problem.tooMany) { try FolderBatch(text:String(repeating:"a\n",count:101),before:.empty) }
        let batch = try FolderBatch(text:"/Users/example/Design/Good\n./not-allowed",before:.empty)
        #expect(throws:FolderBatch.Problem.emptySelection) { try batch.plan(selecting:[],names:[:]) }
        #expect(throws:ShortcutProblem.stale) { try batch.plan(selecting:[1,2],names:[:]) }
        #expect(throws:ShortcutProblem.name) { try batch.plan(selecting:[1],names:[1:"  "]) }
        #expect(throws:ShortcutProblem.name) { try batch.plan(selecting:[1],names:[1:"bad/label"]) }
    }

    @Test func respectsRemainingCapacityAndBlankLines() async throws {
        let base = try await saved()
        let paths = (1...100).map { "/Users/example/Work/Project \($0)" }
        let batch = try FolderBatch(text:"\n"+paths.joined(separator:"\n"),before:base)
        #expect(batch.rows.count == 100)
        #expect(batch.rows.first?.line == 2)
        #expect(throws:ShortcutProblem.limit) { try batch.plan(selecting:Set(2...101),names:[:]) }
        #expect(try batch.plan(selecting:Set(2...100),names:[:]).after.count == 100)
    }

    @Test func optionalSingleNameAndLongNamesAreUsable() throws {
        let first = "/Volumes/External/Test Photos"
        #expect(FolderBatch.suggestedName(for:first) == "Test Photos")
        #expect(FolderBatch.suggestedName(for:"/Users/me/Downloads") == nil)
        let text = first + "\n/Users/example/Workspace/" + String(repeating:"b",count:101)
        let batch = try FolderBatch(text:text,before:.empty)
        #expect(batch.rows.count == 2)
        #expect(batch.rows[1].name == "Project 2")
        #expect(try batch.plan(selecting:[2],names:[2:"Long name"]).after[0].folder?.count == 126)
    }

    @Test func renameWarningsNeverCommitTruncatedText() throws {
        let group = try FolderBatch(text:"/Users/example/Team/Orbit\n/Users/example/Studio/Orbit",before:.empty)
        var edits = FolderBatch.Edits()
        let row = group.rows[1]
        edits.update("Orbit Studio",for:row)
        for input in [String(repeating:" ",count:160) + "Other", String(repeating:"🌍",count:100)] {
            edits.update(input,for:row)
            #expect(edits.name(for:row) == "Orbit Studio")
            #expect(edits.issues(in:group,selecting:[1,2])[2] != nil)
            #expect(edits.issues(in:group,selecting:[1]).isEmpty)
            #expect(throws:ShortcutProblem.name) { try edits.plan(in:group,selecting:[2]) }
            #expect(try edits.plan(in:group,selecting:[1]).after.count == 1)
        }
        for input in ["   ","   ORBIT ","bad/name","otp 123456"] {
            edits.update(input,for:row)
            #expect(edits.issues(in:group,selecting:[1,2])[2] != nil)
            #expect(throws:ShortcutProblem.name) { try edits.plan(in:group,selecting:[1,2]) }
        }
        edits.update(row.name,for:row)
        #expect(edits.issues(in:group,selecting:[1,2]).isEmpty)
        #expect(try edits.plan(in:group,selecting:[1,2]).after.last?.label == "Orbit 2")
    }
}
