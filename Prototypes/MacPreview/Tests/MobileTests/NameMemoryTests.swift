import Foundation
import CryptoKit
import Testing
@testable import MobileUI

private struct SampleKey:NameFileKey {
    let material = SymmetricKey(size:.bits256)
    func key(create:Bool) throws -> SymmetricKey { material }
    func removeKey() throws {}
}

private struct UnavailableKey:NameFileKey {
    func key(create:Bool) throws -> SymmetricKey { throw NameFileProblem.unavailable }
    func removeKey() throws { throw NameFileProblem.unavailable }
}

@Suite("Protected names on this device")
struct NameMemoryTests {
    private func location() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("AgentHubNames-"+UUID().uuidString,isDirectory:true)
    }
    private func list(_ names:[String] = ["Wallet","Café"]) -> NameList {
        NameList(accounts:[.init(name:"Personal",projects:names),.init(name:"Study",projects:["Pocket"])])
    }

    @Test @MainActor func noSaveBeforeConsentAndNoDraftAfterRelaunch() async throws {
        let root = location()
        let key = SampleKey()
        let first = CompanionModel(nameFile:NameFile(root:root,key:key))
        await first.loadNames()
        #expect(first.nameMemory.phase == .temporary)
        first.startRequest()
        let editor = try #require(first.requestWindow)
        let plan = try editor.plan("Wallet\nGarden",as:.add)
        #expect(editor.apply(plan))
        editor.pad.update("Do not save this sentence.")
        editor.pad.choose(.review)
        first.requestWindow = nil
        #expect(first.addLabels("Desk\nLab"))
        #expect(!FileManager.default.fileExists(atPath:root.path))
        first.rememberNames()
        await first.nameMemory.settled()
        #expect(first.nameMemory.phase == .saved)
        first.startRequest()
        let other = try #require(first.requestWindow)
        let batch = try other.plan("Wallet",as:.add)
        #expect(other.apply(batch))
        other.pad.update("Private test note")
        // Names must survive even if the person has not yet closed the editor.
        await first.nameMemory.settled()
        let file = root.appendingPathComponent(NameFile.filename)
        let ciphertext = try Data(contentsOf:file)
        for item in ["Wallet","Garden","Desk","Lab","sentence","Private test note"] {
            #expect(ciphertext.range(of:Data(item.utf8)) == nil)
        }
        let raw = try AES.GCM.open(AES.GCM.SealedBox(combined:ciphertext),using:key.material,authenticating:NameFile.context)
        let payload = try #require(String(data:raw,encoding:.utf8))
        #expect(payload == #"{"accounts":[{"name":"Personal","projects":["Wallet","Garden"]},{"name":"Study","projects":[]},{"name":"Desk","projects":["Wallet"]},{"name":"Lab","projects":[]}],"version":1}"#)
        let second = CompanionModel(nameFile:NameFile(root:root,key:key))
        await second.loadNames()
        #expect(second.nameMemory.phase == .saved)
        #expect(second.profiles.map(\.name) == ["Personal","Study","Desk","Lab"])
        #expect(second.projectRows.map(\.title) == ["Wallet","Garden"])
        #expect(second.profiles.map(\.id) != first.profiles.map(\.id))
        #expect(second.draftTotal == 0)
        second.changeAccount(second.profiles[2].id)
        #expect(second.projectRows.map(\.title) == ["Wallet"] && second.draftTotal == 0)
        second.startRequest(project:second.projectRows[0].id)
        #expect(second.requestPad?.draft.detail == "")
        second.requestWindow = nil
        second.forgetNames()
        await second.nameMemory.settled()
        #expect(second.nameMemory.phase == .temporary && second.projectRows.count == 1)
        #expect(!FileManager.default.fileExists(atPath:file.path))
        let third = CompanionModel(nameFile:NameFile(root:root,key:key))
        await third.loadNames()
        #expect(third.profiles.count == 2 && third.projectRows.isEmpty)
    }

    @Test @MainActor func rapidChangesKeepOnlyTheLatestNamesAndNeverReenableSaving() async throws {
        let root = location()
        let key = SampleKey()
        let memory = NameMemory(file:NameFile(root:root,key:key))
        await memory.load { _ in Issue.record("Unexpected saved state") }
        memory.save(list(["Ignored"]))
        #expect(memory.phase == .temporary)
        memory.save(list(["Initial"]),explicit:true)
        for i in 1...30 { memory.save(list(["Stage \(i)"])) }
        // These changes are made before the writer can return to the main actor.
        memory.save(list(["Latest"]))
        await memory.settled()
        #expect(memory.phase == .saved)
        let reader = NameFile(root:root,key:key)
        #expect(try await reader.read() == list(["Latest"]))
        memory.forget()
        memory.save(list(["Too late"]))
        await memory.settled()
        #expect(memory.phase == .temporary)
        memory.save(list(["Still off"]))
        await memory.settled()
        #expect(try await reader.read() == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath:root.path).isEmpty)
    }

    @Test @MainActor func interruptionBeforeFirstCommitOffersExplicitRemoval() async throws {
        let root = location()
        let key = SampleKey()
        let file = NameFile(root:root,key:key)
        #expect(try await file.read() == nil)
        try await file.save(list())
        let target = root.appendingPathComponent(NameFile.filename)
        let pending = root.appendingPathComponent("Names.pending")
        // Model a first launch interrupted just before the atomic rename.
        try FileManager.default.moveItem(at:target,to:pending)
        let bytes = try Data(contentsOf:pending)
        let session = CompanionModel(nameFile:NameFile(root:root,key:key))
        await session.loadNames()
        #expect(session.nameMemory.phase == .blocked && session.projectRows.isEmpty)
        session.rememberNames()
        await session.nameMemory.settled()
        #expect(try Data(contentsOf:pending) == bytes)
        #expect(!FileManager.default.fileExists(atPath:target.path))
        session.forgetNames()
        await session.nameMemory.settled()
        #expect(session.nameMemory.phase == .temporary)
        #expect(try FileManager.default.contentsOfDirectory(atPath:root.path).isEmpty)
    }

    @Test func previouslyCommittedListWinsAfterInterruptedUpdate() async throws {
        let root = location()
        let key = SampleKey()
        let file = NameFile(root:root,key:key)
        #expect(try await file.read() == nil)
        try await file.save(list())
        let target = root.appendingPathComponent(NameFile.filename)
        let pending = root.appendingPathComponent("Names.pending")
        try FileManager.default.copyItem(at:target,to:pending)
        let separate = root.appendingPathComponent("other-settings")
        try Data([4,2]).write(to:separate)
        let reopened = NameFile(root:root,key:key)
        #expect(try await reopened.read() == list())
        try await reopened.save(list(["Updated"]))
        #expect(try await reopened.read() == list(["Updated"]))
        #expect(!FileManager.default.fileExists(atPath:pending.path))
        try await reopened.forget()
        #expect(try Data(contentsOf:separate) == Data([4,2]))
    }

    @Test func malformedOrUnrelatedDataCannotReplaceAList() async throws {
        let root = location()
        let key = SampleKey()
        let store = NameFile(root:root,key:key)
        #expect(try await store.read() == nil)
        try await store.save(list())
        let target = root.appendingPathComponent(NameFile.filename)
        let evidence = try Data(contentsOf:target)
        let wrong = NameFile(root:root,key:SampleKey())
        await #expect(throws:NameFileProblem.unavailable) { _ = try await wrong.read() }
        await #expect(throws:NameFileProblem.changed) { try await wrong.save(list(["Different"])) }
        #expect(try Data(contentsOf:target) == evidence)
        let second = NameFile(root:root,key:key)
        #expect(try await second.read() == list())
        try await second.save(list(["Different"]))
        await #expect(throws:NameFileProblem.changed) { try await store.save(list(["Stale"])) }
        await #expect(throws:NameFileProblem.changed) { try await store.forget() }
        #expect(try await second.read() == list(["Different"]))
        try Data("unreadable".utf8).write(to:target,options:.atomic)
        await #expect(throws:NameFileProblem.unavailable) { _ = try await second.read() }
        await #expect(throws:NameFileProblem.changed) { try await second.save(list()) }
        #expect(try Data(contentsOf:target) == Data("unreadable".utf8))
        try await second.forget()
        #expect(try await second.read() == nil)
    }

    @Test func rejectPathsControlDataReservedFieldsAndDuplicates() throws {
        for bad in [["Wallet","wallet"],["Notes","/Users/example"],["Quick draft"],["OTP 123456"],
                    ["Design\u{200B}Team"],["project\nNew"],[" x "],(1...33).map { "Project \($0)" }] {
            #expect(throws:NameFileProblem.invalid) { _ = try list(bad).encoded() }
        }
        for label in ["Personal","Stúdy","abc@example.org","token","123456","a\nb","  Lab"] {
            let names = NameList(accounts:list().accounts + [.init(name:label,projects:[])])
            #expect(throws:NameFileProblem.invalid) { _ = try names.encoded() }
        }
        for json in [#"{"accounts":[],"version":2}"#,
                     #"{"accounts":[{"name":"Personal","projects":[]},{"name":"Study","projects":[]}],"draft":"No","version":1}"#] {
            #expect(throws:NameFileProblem.invalid) { _ = try NameList.decode(Data(json.utf8)) }
        }
        let valid = list(["ملاحظات","Café Notes","Study group"])
        #expect(try NameList.decode(valid.encoded()) == valid)
    }

    @Test func onlyThePrivateRegularFileCanBeRemoved() async throws {
        let root = location()
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let other = root.appendingPathComponent("untouched")
        try Data([1,2,3]).write(to:other)
        let target = root.appendingPathComponent(NameFile.filename)
        try FileManager.default.createSymbolicLink(at:target,withDestinationURL:other)
        let store = NameFile(root:root,key:SampleKey())
        await #expect(throws:NameFileProblem.unavailable) { _ = try await store.read() }
        await #expect(throws:NameFileProblem.changed) { try await store.save(list()) }
        await #expect(throws:NameFileProblem.self) { try await store.forget() }
        #expect(try Data(contentsOf:other) == Data([1,2,3]))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath:target.path) == other.path)
    }

    @Test @MainActor func unavailableKeyNeverWritesPlaintextOrReportsSuccess() async throws {
        let root = location()
        let model = CompanionModel(nameFile:NameFile(root:root,key:UnavailableKey()))
        await model.loadNames()
        model.rememberNames()
        await model.nameMemory.settled()
        #expect(model.nameMemory.phase == .unsaved)
        #expect(!FileManager.default.fileExists(atPath:root.appendingPathComponent(NameFile.filename).path))
        #expect(model.addLabel("Design"))
        #expect(model.nameMemory.phase == .unsaved)
    }
}
