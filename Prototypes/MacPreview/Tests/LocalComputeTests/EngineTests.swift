import Foundation
import Testing
@testable import LocalCompute

@Suite("Local inference",.serialized)
struct EngineTests {
    @Test func isolatedAdmission() async throws {
        let v = ModelVault(root:URL.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let service = LocalService(vault:v,resources:{ machine() })
        let scope = LocalContext(project:"example",account:"A",draft:"Note",visit:UUID())
        let profile = try #require(ModelProfile.find("1.7b"))
        await #expect(throws:ComputeProblem.off) {
            try await service.generate(model:profile,job:.clean,note:"Note",in:scope,
                                       cloud:.quotaExhausted,allowed:false,explicitLocal:false)
        }
        await #expect(throws:ComputeProblem.blocked) {
            try await service.generate(model:profile,job:.clean,note:"Note",in:scope,cloud:.refused,allowed:true,explicitLocal:true)
        }
        let expected = NativeModel.available ? ComputeProblem.missing : .unavailable
        await #expect(throws:expected) {
            try await service.generate(model:profile,job:.clean,note:"Note",in:scope,cloud:.quotaExhausted,allowed:true,explicitLocal:false)
        }
        #expect(!FileManager.default.fileExists(atPath:v.root.path))
    }

    @Test func noInstallBeforeConsent() async throws {
        let path = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let vault = ModelVault(root:path)
        let service = LocalService(vault:vault,resources:{ machine() })
        let model = try #require(ModelProfile.find("1.7b"))
        await #expect(throws:ComputeProblem.aborted) {
            try await service.install(model,confirmed:false)
        }
        await #expect(throws:ComputeProblem.aborted) {
            try await service.install(model,from:path.appendingPathComponent("unknown"),confirmed:false)
        }
        #expect(!FileManager.default.fileExists(atPath:path.path))
    }

    // This optional integration check installs a *temporary test copy* only.
    // The native app, production vault and Finder source are never changed.
    @Test(.enabled(if:ProcessInfo.processInfo.environment["AGENTHUB_TEST_COPY"] == "1" &&
                   ProcessInfo.processInfo.environment["AGENTHUB_TEST_GGUF"] != nil))
    func selectedFileToSuggestion() async throws {
        let env = ProcessInfo.processInfo.environment
        let original = URL(fileURLWithPath:try #require(env["AGENTHUB_TEST_GGUF"]))
        let model = try #require(ModelProfile.find(env["AGENTHUB_TEST_MODEL"] ?? "1.7b"))
        let root = URL.temporaryDirectory.appendingPathComponent("ModelTest-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let vault = ModelVault(root:root)
        let service = LocalService(vault:vault)
        try #require(NativeModel.available)
        if let reason = MacResources.current().runBlock(model) { throw reason }
        try await service.install(model,from:original,confirmed:true)
        let installed = await service.inventory()
        #expect(installed.installed == [model.id])
        let note = "Sam moved the design review to Friday."
        let scope = LocalContext(project:"Wallet",account:"Design",draft:note,visit:UUID())
        let result = try await service.generate(model:model,job:.summary,note:note,in:scope,
                                                cloud:.quotaExhausted,allowed:true,explicitLocal:false)
        #expect(result.text.localizedCaseInsensitiveContains("Friday"))
        #expect(result.canUse(in:scope))
        #expect(!result.canUse(in:.init(project:"Wallet",account:"Personal",draft:note,visit:scope.visit)))
        #expect(result.peakGrowth <= model.budget)
        try await service.remove(model,confirmed:true)
        let empty = await service.inventory()
        #expect(empty.existing.isEmpty)
        let file = try FileHandle(forReadingFrom:original)
        defer { try? file.close() }
        try ModelVault.verify(file,model:model)
        print("Verified temporary copy, quota route, account scope, removal and unchanged original")
    }

    // The input path is supplied manually to this test process only. This test
    // never starts a server, changes the original, or fetches any weights.
    @Test(.enabled(if:ProcessInfo.processInfo.environment["AGENTHUB_TEST_GGUF"] != nil))
    func installedModel() async throws {
        try #require(NativeModel.available)
        let env = ProcessInfo.processInfo.environment
        let file = try FileHandle(forReadingFrom:URL(fileURLWithPath:try #require(env["AGENTHUB_TEST_GGUF"])))
        defer { try? file.close() }
        let model = try #require(ModelProfile.find(env["AGENTHUB_TEST_MODEL"] ?? "1.7b"))
        let resources = MacResources.current()
        print("Live resources", resources.ram,"GiB, headroom MiB",resources.available/mebibyte,"pressure OK",resources.normalPressure)
        if let block = resources.runBlock(model) { throw block }
        try ModelVault.verify(file,model:model)
        let note = "The team moved the wallet review to Friday at 10 am. Sam will check the offline screen before the meeting."
        let scope = LocalContext(project:"Example",account:"Example",draft:note,visit:UUID())
        let job = TextJob.summary
        let prompt = try job.prompt(for:note)
        let start = ContinuousClock.now
        let result = try await NativeModel.run(file:file,model:model,prompt:prompt,job:job,context:scope,resources:.current())
        print("Live model",model.name,"time",start.duration(to:.now),"peak growth MiB",result.peakGrowth/mebibyte)
        print("Sample suggestion",result.text)
        #expect(result.text.lowercased().contains("friday"))
        #expect(result.canUse(in:scope) && result.peakGrowth <= model.budget)
        #expect(result.peakGrowth > 0)
        if env["AGENTHUB_TEST_ALL_JOBS"] == "1" {
            for kind in TextJob.allCases where kind != .summary {
                try file.seek(toOffset:0)
                let testNote = kind == .route ? "Airplane mode causes the form to lose an unsent message." : note
                let clock = ContinuousClock.now
                let sample = try await NativeModel.run(file:file,model:model,prompt:kind.prompt(for:testNote),
                    job:kind,context:scope,resources:.current())
                print("Tested job",kind.rawValue,"time",clock.duration(to:.now),"peak growth MiB",sample.peakGrowth/mebibyte)
                print("Sample suggestion", sample.text)
                #expect(!sample.text.isEmpty && sample.peakGrowth <= model.budget)
                if kind == .route { #expect(["Engineering","Needs review"].contains(sample.text)) }
                if kind == .tags { #expect((1...3).contains(sample.text.split(separator:",").count)) }
            }
        }
        try file.seek(toOffset:0)
        await #expect(throws:ComputeProblem.resources) {
            try await NativeModel.run(file:file,model:model,prompt:prompt,job:job,context:scope,resources:.current(),overrunLimit:1024)
        }
        try file.seek(toOffset:0)
        let task = Task {
            try await NativeModel.run(file:file,model:model,prompt:prompt,job:job,context:scope,resources:.current())
        }
        try await Task.sleep(for:.milliseconds(15))
        task.cancel()
        await #expect(throws:CancellationError.self) { try await task.value }
    }
}
