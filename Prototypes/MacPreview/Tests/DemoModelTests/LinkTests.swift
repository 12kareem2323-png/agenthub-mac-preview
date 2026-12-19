import Foundation
import Testing
@testable import DemoModel

@Suite("Project shortcuts")
struct LinkTests {
    func fixture(_ index:Int = 1) throws -> ProjectLink {
        try ProjectLink(label:"Desk \(index)",folder:"/Users/demo/Projects/Studio \(index)")
    }
    func directory() -> URL { FileManager.default.temporaryDirectory.appending(path:"hub-test-" + UUID().uuidString) }
    @Test func perProjectRequestPrivacy() throws {
        let first = try ProjectLink(label:"Prototype Lab",folder:"/Users/example/Lab/Sandbox & A#1")
        let message = "Explain what the label means on the home screen and suggest a clearer name"
        for action in ProjectTask.allCases {
            #expect(try action.composed(message) == message + "\n\n" + action.prompt)
            #expect(try action.composed("") == action.prompt)
            for bad in ["seed phrase: placeholder","password=something",String(repeating:"test ",count:12),
                        String(repeating:"f",count:64),String(repeating:"a",count:1001),"abc\u{200b}def"] {
                #expect(throws:PreviewIssue.self) { try action.composed(bad) }
            }
        }
        let url = try CodexTarget.draft(first,nil).address()
        let params = try #require(URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems)
        #expect(params == [URLQueryItem(name:"path",value:first.folder)])
        #expect(!url.absoluteString.contains("prompt"))
    }
    @Test func convenientFilters() throws {
        let local = try fixture()
        let cloud = try ProjectLink(label:"Music",folder:"/Users/demo/Library/CloudStorage/OneDrive-Work/Audio",thread:.init())
        let thread = try ProjectLink(label:"Garden",thread:.init())
        #expect(ProjectSource.all.matches(cloud,query:"oneDRIVE mu"))
        #expect(ProjectSource.local.matches(local,query:"des"))
        #expect(!ProjectSource.local.matches(thread,query:""))
        #expect(!ProjectSource.local.matches(cloud,query:""))
        #expect(ProjectSource.chat.matches(thread,query:""))
        #expect(ProjectSource.chat.matches(cloud,query:""))
        #expect(ProjectSource.cloud.matches(cloud,query:""))
        #expect(!ProjectSource.chat.matches(local,query:""))
        #expect(!ProjectSource.all.matches(local,query:"/Users"))
    }
    @Test func verificationCodesStayOutOfDraftsAndExports() throws {
        for value in ["login code 123456", "Verification code: 123-456", "one-time code is 1234",
                      "sign-in code 654321", "OTP = 4321", "recovery code\n123456"] {
            #expect(throws:PreviewIssue.sensitive) { try ProjectTask.ask.composed(value) }
            #expect(throws:PreviewIssue.sensitive) { try Lab.guardExample(value) }
        }
        try Lab.guardExample("Explain the verification code screen on iOS 17.")
    }
    @Test func editAndReorderAreReversible() async throws {
        let store=ShortcutVault(testDirectory:directory())
        let first=try fixture(), second=try fixture(2)
        let saved=try await store.approve(ShortcutChangeSet(before:.empty,after:[first,second]))
        let renamed=try ProjectLink(label:"Notes",folder:first.folder)
        let edit=try ShortcutChangeSet.edit(first,to:renamed,in:saved)
        #expect(edit.isEdit && edit.additions == [renamed] && edit.removals == [first])
        #expect(throws:ShortcutProblem.name) { try ShortcutChangeSet.edit(first,to:second,in:saved) }
        #expect(throws:ShortcutProblem.stale) { try ShortcutChangeSet.moveFirst(renamed,in:saved) }
        #expect(try await store.snapshot() == saved)
        let changed = try await store.approve(edit)
        #expect(changed.entries == [renamed,second])
        let order=try ShortcutChangeSet.moveFirst(second,in:changed)
        #expect(order.isReorder && !order.isEdit && order.after == [second,renamed])
        let ordered=try await store.approve(order)
        let undone=try await store.approve(ShortcutChangeSet(before:ordered,after:changed.entries,undo:true))
        #expect(undone.entries == changed.entries)
        let restored=try await store.approve(ShortcutChangeSet(before:undone,after:saved.entries,undo:true))
        #expect(restored.entries == saved.entries)
    }
    @Test func onlyDocumentedDestinations() throws {
        let id = UUID()
        let expected = "codex://threads/\(id.uuidString.lowercased())"
        #expect(try ProjectLink.parseChat(expected) == id)
        #expect(try ProjectLink.parseChat(id.uuidString) == id)
        #expect(try CodexTarget.existing(id).address().absoluteString == expected)
        #expect(try CodexTarget.connections.address().absoluteString == "codex://settings/connections/computer")
        for bad in ["https://example.com","codex://settings","codex://threads/../new",expected+"?prompt=go",expected+"#x"] {
            #expect(throws: ShortcutProblem.chat) { try ProjectLink.parseChat(bad) }
        }
    }
    @Test func pathIsOneComponentAndDraftCannotAutoSend() throws {
        let path = "/Users/demo/Work/Design + Art & Music #2?prompt=changed"
        let item = try ProjectLink(label:"Name stays private",folder:path)
        for action in ProjectTask.allCases {
            let url = try CodexTarget.draft(item,action).address()
            let query = try #require(URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems)
            #expect(url.scheme == "codex" && url.host == "new" && url.fragment == nil)
            #expect(query.map(\.name) == ["path","prompt"])
            #expect(query[0].value == path)
            #expect(query[1].value?.hasPrefix(action.text) == true)
            #expect(!url.absoluteString.contains("private%20Name"))
            #expect(url.absoluteString.contains("%2B") && !url.absoluteString.contains("Name%20stays"))
        }
        let alone = try ProjectLink(label:"A",thread:UUID())
        #expect(throws: ShortcutProblem.location) { try CodexTarget.draft(alone,.ask).address() }
    }
    @Test func specificFinderCloudProjects() throws {
        let base = "/Users/demo/Library/"
        let providers=["CloudStorage/Dropbox-Personal":"Dropbox","CloudStorage/GoogleDrive-example/My Drive":"Google Drive",
                       "CloudStorage/OneDrive-Work":"OneDrive","CloudStorage/Box":"Box",
                       "Mobile Documents/com~apple~CloudDocs":"iCloud Drive"]
        for (path,name) in providers {
            let item=try ProjectLink(label:"Field work",folder:base+path+"/Folder")
            #expect(item.provider == name)
            #expect(throws: ShortcutProblem.location) { try ProjectLink(label:"Drive",folder:base+path) }
        }
        #expect(throws: ShortcutProblem.location) {
            try ProjectLink(label:"Unsafe",folder:base+"CloudStorage/Dropbox/../Keychains")
        }
        #expect(throws: ShortcutProblem.location) {
            try ProjectLink(label:"Other",folder:base+"Mobile Documents/com~example~Untrusted/Foo")
        }
    }

    @Test func rejectBroadPathsAndSpoofing() throws {
        for bad in ["/","/Users/demo","/Users/demo/Downloads","/Users/demo/Desktop","/Volumes/NAS",
                    "/Users/demo/.ssh/a","/Users/demo/Library/logs","/Users/demo/Desk/../file",
                    "/Users/demo/Desk/%2E%2E","/Users/demo/Desk/%2Ftmp","/Users/demo/Desk/\u{202e}abc",
                    "/Users/demo/Keychains/test","/Users/demo/Work/Finder.app","/Users/demo/Work/wallet.dat",
                    "https://example.org","/Users/demo/Work/api_key=demo","file:///Users/demo/Work/X"] {
            #expect(throws: ShortcutProblem.location) { try ProjectLink(label:"Project",folder:bad) }
        }
        #expect(throws: ShortcutProblem.name) { try ProjectLink(label:"Code\u{200e}x",thread:UUID()) }
        #expect(throws: ShortcutProblem.missing) { try ProjectLink(label:"Empty") }
        #expect(throws: ShortcutProblem.limit) { try ProjectLink.candidates(Data(repeating:65,count:65_537)) }
        #expect(throws: ShortcutProblem.malformed) { try ProjectLink.candidates(Data("[{}]".utf8)) }
        let good = try fixture()
        #expect(throws: ShortcutProblem.name) { try ProjectLink.validate([good,good]) }
        #expect(try ProjectLink.candidates(JSONEncoder().encode([good])) == [good])
        #expect(throws: ShortcutProblem.limit) { try ProjectLink.validate((1...101).map(fixture)) }
    }

    @Test func approvalIsAtomicPrivateAndStaleChangesFail() async throws {
        let root=directory()
        let store=ShortcutVault(testDirectory:root)
        let a=try fixture()
        let initial=try await store.snapshot()
        let plan=try ShortcutChangeSet(before:initial,after:[a])
        #expect(!FileManager.default.fileExists(atPath:root.path))
        let saved=try await store.approve(plan)
        #expect(saved.entries == [a] && saved.previous == [])
        #expect(try await ShortcutVault(testDirectory:root).snapshot() == saved)
        let file=root.appending(path:"Shortcuts.json")
        let fileInfo=try FileManager.default.attributesOfItem(atPath:file.path)
        #expect((fileInfo[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        let rootInfo=try FileManager.default.attributesOfItem(atPath:root.path)
        #expect((rootInfo[.posixPermissions] as? NSNumber)?.intValue == 0o700)
        await #expect(throws: ShortcutProblem.stale) { try await store.approve(plan) }
        let newer = try ShortcutChangeSet(before:saved,after:[a,try fixture(2)])
        let oldData=try Data(contentsOf:file)
        await #expect(throws: ShortcutProblem.saving) {
            try await store.commit(newer,beforeRename:{throw ShortcutProblem.saving})
        }
        #expect(try Data(contentsOf:file) == oldData)
        #expect(try await store.snapshot() == saved)
        #expect(try FileManager.default.contentsOfDirectory(atPath:root.path) == ["Shortcuts.json"])
        let after=try await store.approve(newer)
        #expect(after.entries.count == 2)
        try Data("{}".utf8).write(to:file)
        await #expect(throws: ShortcutProblem.malformed) {
            try await store.approve(ShortcutChangeSet(before:after,after:[]))
        }
        #expect(try Data(contentsOf:file) == Data("{}".utf8))
    }
    @Test func unrelatedStageCannotReplaceApprovedListOrBeDeleted() async throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at:root) }
        let store = ShortcutVault(testDirectory:root)
        let original = try fixture(), second = try fixture(2)
        let saved = try await store.approve(ShortcutChangeSet(before:.empty,after:[original]))
        let next = try ShortcutChangeSet(before:saved,after:[second])
        let other = Data("Independent file".utf8)
        await #expect(throws:ShortcutProblem.stale) {
            try await store.commit(next) {
                let files = FileManager.default
                let names = try files.contentsOfDirectory(atPath:root.path)
                let name = try #require(names.first { $0.hasPrefix("writing-") })
                let path = root.appending(path:name)
                try files.moveItem(at:path,to:root.appending(path:"moved"))
                try other.write(to:path,options:.withoutOverwriting)
            }
        }
        #expect(try await store.snapshot() == saved)
        let names = try FileManager.default.contentsOfDirectory(atPath:root.path)
        let name = try #require(names.first { $0.hasPrefix("writing-") })
        #expect(try Data(contentsOf:root.appending(path:name)) == other)
    }

    @Test func editedStageCannotReplaceReviewedData() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at:root) }
        let ledger = LocalLedger(root:root,kind:.accounts)
        let original = Data("Original".utf8)
        try ledger.replace { _ in (original,()) }
        #expect(throws:ShortcutProblem.stale) {
            try ledger.replace(beforeRename:{
                let names = try FileManager.default.contentsOfDirectory(atPath:root.path)
                let name = try #require(names.first { $0.hasPrefix("writing-") })
                let handle = try FileHandle(forWritingTo:root.appending(path:name))
                defer { try? handle.close() }
                try handle.write(contentsOf:Data("Modified".utf8))
            }) { _ in (Data("Expected".utf8),()) }
        }
        #expect(try ledger.read() == original)
        #expect(try FileManager.default.contentsOfDirectory(atPath:root.path) == ["Accounts.json"])
    }
    @Test func fiftyRevisionsCanBeRestored() async throws {
        let store=ShortcutVault(testDirectory:directory())
        var view=ShortcutSnapshot.empty
        for n in 1...53 {
            view = try await store.approve(ShortcutChangeSet(before:view,after:[fixture(n)]))
        }
        #expect(view.undoCount == 50)
        for n in stride(from:52,through:3,by:-1) {
            let previous = try #require(view.previous)
            #expect(previous == [try fixture(n)])
            view = try await store.approve(ShortcutChangeSet(before:view,after:previous,undo:true))
        }
        #expect(view.previous == nil)
    }
    @Test func linksAndUnexpectedPermissionsFailClosed() async throws {
        let root=directory()
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let outside=root.appending(path:"dummy.json")
        try Data("synthetic".utf8).write(to:outside)
        try FileManager.default.createSymbolicLink(at:root.appending(path:"Shortcuts.json"),withDestinationURL:outside)
        let store=ShortcutVault(testDirectory:root)
        await #expect(throws: ShortcutProblem.malformed) { try await store.snapshot() }
        await #expect(throws: ShortcutProblem.malformed) {
            try await store.approve(ShortcutChangeSet(before:.empty,after:[fixture()]))
        }
        #expect(try Data(contentsOf:outside) == Data("synthetic".utf8))
        let insecure=directory()
        try FileManager.default.createDirectory(at:insecure,withIntermediateDirectories:true)
        try FileManager.default.setAttributes([.posixPermissions:0o755],ofItemAtPath:insecure.path)
        let unsafe=ShortcutVault(testDirectory:insecure)
        await #expect(throws: ShortcutProblem.saving) { try await unsafe.snapshot() }
    }
}
