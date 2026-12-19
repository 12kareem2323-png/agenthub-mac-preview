import CryptoKit
import Foundation
import Testing
@testable import LocalCompute

private let sample = Data("GGUF-SyntheticTestFixture".utf8) + Data(repeating:0x31,count:16384)
private func profile(_ bytes:Data = sample) -> ModelProfile {
    let hash = SHA256.hash(data:bytes).map{String(format:"%02x",$0)}.joined()
    return .init(id:"test",size:UInt64(bytes.count),sha256:hash,minimumGiB:8,budgetMiB:1280,recommendedGiB:8)
}
private func temporary() -> ModelVault {
    ModelVault(root:URL.temporaryDirectory.appendingPathComponent("AgentHub-test-" + UUID().uuidString,isDirectory:true))
}
private func discardTest(_ v:ModelVault) {
    if v.root.lastPathComponent.hasPrefix("AgentHub-test-") { try? FileManager.default.removeItem(at:v.root) }
}
private func response(_ url:URL,status:Int = 200,headers:[String:String] = [:]) -> HTTPURLResponse {
    HTTPURLResponse(url:url,statusCode:status,httpVersion:"HTTP/1.1",
                    headerFields:["Content-Type":"application/octet-stream","X-Content-Type-Options":"nosniff","Content-Length":String(sample.count)].merging(headers,uniquingKeysWith:{ _,b in b }))!
}

private final class EventCount:@unchecked Sendable {
    private let lock = NSLock()
    private var events = [TransferProgress]()
    func record(_ progress:TransferProgress) { lock.withLock { events.append(progress) } }
    func read() -> [TransferProgress] { lock.withLock { events } }
}

/// Fixture transport. Only the separately gated delivery test uses a live connection.
private final class ModelResponse:URLProtocol,@unchecked Sendable {
    override class func canInit(with request:URLRequest) -> Bool { true }
    override class func canonicalRequest(for request:URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard request.url == profile().url, request.httpMethod == "GET" else {
            client?.urlProtocol(self,didFailWithError:URLError(.badURL))
            return
        }
        client?.urlProtocol(self,didReceive:response(request.url!),cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self,didLoad:sample.prefix(2))
        client?.urlProtocol(self,didLoad:sample.dropFirst(2))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
private final class WaitingResponse:URLProtocol,@unchecked Sendable {
    override class func canInit(with request:URLRequest) -> Bool { true }
    override class func canonicalRequest(for request:URLRequest) -> URLRequest { request }
    override func startLoading() {
        client?.urlProtocol(self,didReceive:response(request.url!),cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self,didLoad:sample.prefix(8192))
    }
    override func stopLoading() {}
}

@Suite("Model transfers and file safety")
struct TransferTests {
    @Test func declinedOrBlockedDownloadDoesNoIO() async throws {
        let vault = temporary(), model = profile()
        defer { discardTest(vault) }
        await #expect(throws:ComputeProblem.aborted) {
            try await ModelTransfer.fetch(model,into:vault,confirmed:false,resources:machine(),testProtocol:ModelResponse.self)
        }
        await #expect(throws:MacResources.Pause.storage) {
            try await ModelTransfer.fetch(model,into:vault,confirmed:true,resources:machine(disk:2),testProtocol:ModelResponse.self)
        }
        let service = LocalService(vault:vault)
        let real = try #require(ModelProfile.find("1.7b"))
        await #expect(throws:ComputeProblem.aborted) { try await service.install(real,confirmed:false) }
        #expect(!FileManager.default.fileExists(atPath:vault.root.path))
    }

    @Test func pinnedResponseAndPrivateRequest() {
        let model = profile()
        let delivery = ModelDelivery(model)
        let request = delivery.request
        #expect(request.url == model.url && request.httpBody == nil && request.httpBodyStream == nil)
        for key in ["Cookie","Authorization","Proxy-Authorization","Referer"] {
            #expect(request.value(forHTTPHeaderField:key) == nil)
        }
        #expect(delivery.accepts(response(model.url)))
        #expect(!delivery.accepts(response(model.url,status:206)))
        #expect(!delivery.accepts(response(model.url,status:307)))
        #expect(!delivery.accepts(response(URL(string:"https://example.invalid/model")!)))
        for pair in [["Content-Length":"5"],["Docker-Content-Digest":"sha256:wrong"],["Content-Encoding":"gzip"],["Content-Range":"bytes 0-2/3"]] {
            #expect(!delivery.accepts(response(model.url,headers:pair)))
        }
    }

    /// The opt-in probe exercises the real app transfer and disk checks. Never
    /// pass a custom download location, real sandbox, or existing model to it.
    @Test(.enabled(if:ProcessInfo.processInfo.environment["AGENTHUB_TEST_DOWNLOAD_06B"] == "YES"))
    func confirmedCatalogueDownload() async throws {
        try #require(NativeModel.available)
        let model = try #require(ModelProfile.find("0.6b"))
        try #require(model.size == 522_640_096)
        let vault = temporary(), events = EventCount()
        let service = LocalService(vault:vault)
        defer { discardTest(vault) }
        let clock = ContinuousClock.now
        try await service.install(model,confirmed:true) { stage in
            if case .downloading(let step) = stage { events.record(step) }
        }
        let steps = events.read()
        try #require(steps.count > 1)
        #expect(steps.map(\.bytes) == steps.map(\.bytes).sorted())
        #expect(steps.allSatisfy { $0.total == model.size })
        #expect(steps.last?.bytes == model.size)
        let state = await service.inventory()
        #expect(state.installed == [model.id])
        let checked = try vault.checked(model)
        try checked.close()
        try await service.remove(model,confirmed:true)
        let empty = await service.inventory()
        #expect(empty.existing.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath:vault.root.path).isEmpty)
        print("Verified catalogue download",model.size,"bytes,",steps.count,"progress updates, rechecked SHA-256, removed copy in",clock.duration(to:.now))
    }

    @Test func progressAndReadThroughSameDescriptor() async throws {
        let vault = temporary(), model = profile(), events = EventCount()
        defer { discardTest(vault) }
        try await ModelTransfer.fetch(model,into:vault,confirmed:true,resources:machine(),
                                      progress:{ events.record($0) },testProtocol:ModelResponse.self)
        #expect(events.read().last?.fraction == 1)
        #expect(events.read().map(\.bytes) == events.read().map(\.bytes).sorted())
        let file = try vault.checked(model)
        defer { try? file.close() }
        #expect(try file.readToEnd() == sample)
        let path = vault.root.appendingPathComponent(vault.name(model))
        let attrs = try FileManager.default.attributesOfItem(atPath:path.path)
        #expect(attrs[.posixPermissions] as? Int == 0o400)
        #expect(throws:ComputeProblem.exists) { try ModelWriter(vault:vault,model:model) }
        #expect(throws:ComputeProblem.aborted) { try vault.remove(model,confirmed:false) }
        #expect(try Data(contentsOf:path) == sample)
        try vault.remove(model,confirmed:true)
        #expect(throws:ComputeProblem.missing) { try vault.checked(model) }
    }

    @Test func partialAndCorruptDataNeverPublish() throws {
        let vault = temporary(), model = profile()
        defer { discardTest(vault) }
        for wrong in [Data("HTML".utf8),sample + Data("x".utf8),Data(sample.dropLast()),Data(sample.dropLast()) + Data("Z".utf8)] {
            #expect(throws:ComputeProblem.integrity) {
                let writer = try ModelWriter(vault:vault,model:model)
                try writer.append(wrong)
                try writer.finish()
            }
            #expect(try FileManager.default.contentsOfDirectory(atPath:vault.root.path).isEmpty)
        }
    }

    @Test func cancelRemovesOnlyStagingFile() async throws {
        let vault = temporary(), model = profile(), events = EventCount()
        defer { discardTest(vault) }
        let task = Task {
            try await ModelTransfer.fetch(model,into:vault,confirmed:true,resources:machine(),
                                          progress:{ events.record($0) },testProtocol:WaitingResponse.self)
        }
        for _ in 0..<300 {
            if !events.read().isEmpty { break }
            try await Task.sleep(for:.milliseconds(10))
        }
        task.cancel()
        await #expect(throws:CancellationError.self) { try await task.value }
        #expect(events.read().first?.bytes == 8192)
        #expect(try FileManager.default.contentsOfDirectory(atPath:vault.root.path).isEmpty)
    }

    @Test func existingFileCannotBeReplaced() throws {
        let vault = temporary(), model = profile()
        defer { discardTest(vault) }
        let writer = try ModelWriter(vault:vault,model:model)
        try writer.append(sample)
        let path = vault.root.appendingPathComponent(vault.name(model))
        let other = Data("Other file".utf8)
        try other.write(to:path,options:.withoutOverwriting)
        #expect(throws:ComputeProblem.exists) { try writer.finish() }
        #expect(try Data(contentsOf:path) == other)
    }

    @Test func cancelledRemovalCannotDeleteSavedCopy() async throws {
        let vault = temporary()
        defer { discardTest(vault) }
        let model = try #require(ModelProfile.find("0.6b"))
        let path = vault.root.appendingPathComponent(vault.name(model))
        try FileManager.default.createDirectory(at:vault.root,withIntermediateDirectories:true)
        try sample.write(to:path)
        let service = LocalService(vault:vault,resources:{ machine() })
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await service.remove(model,confirmed:true)
        }
        await #expect(throws:CancellationError.self) { try await cancelled.value }
        #expect(try Data(contentsOf:path) == sample)
    }

    @Test func cleanupLeavesAnUnrelatedReplacementAlone() throws {
        let vault = temporary(), model = profile()
        defer { discardTest(vault) }
        let files = FileManager.default
        var writer:ModelWriter? = try ModelWriter(vault:vault,model:model)
        try writer?.append(sample)
        let names = try files.contentsOfDirectory(atPath:vault.root.path)
        let staging = vault.root.appendingPathComponent(try #require(names.first { $0.hasSuffix(".partial") }))
        let moved = vault.root.appendingPathComponent("original")
        try files.moveItem(at:staging,to:moved)
        let replacement = Data("Independent file".utf8)
        try replacement.write(to:staging,options:.withoutOverwriting)
        #expect(throws:ComputeProblem.integrity) { try writer?.finish() }
        writer = nil
        #expect(try Data(contentsOf:staging) == replacement)
        #expect(try Data(contentsOf:moved) == sample)
        #expect(throws:ComputeProblem.missing) { try vault.checked(model) }
    }

    @Test func writableOrSharedModelIsNeverLoaded() throws {
        let vault = temporary(), model = profile()
        defer { discardTest(vault) }
        let writer = try ModelWriter(vault:vault,model:model)
        try writer.append(sample)
        try writer.finish()
        let path = vault.root.appendingPathComponent(vault.name(model))
        for mode in [0o600,0o444] {
            try FileManager.default.setAttributes([.posixPermissions:mode],ofItemAtPath:path.path)
            #expect(throws:ComputeProblem.integrity) { try vault.checked(model) }
        }
        try vault.remove(model,confirmed:true)
        #expect(throws:ComputeProblem.missing) { try vault.checked(model) }
    }

    @Test func vanishedDiskReserveStopsBeforePublishing() throws {
        let vault = temporary(), model = profile()
        defer { discardTest(vault) }
        let reserve = machine().diskReserve
        var space = model.size + reserve
        var writer:ModelWriter? = try ModelWriter(vault:vault,model:model,diskReserve:reserve,
                                                 freeBytes:{ _ in space })
        try writer?.append(sample)
        space = reserve - 1
        #expect(throws:MacResources.Pause.storage) { try writer?.finish() }
        writer = nil
        #expect(try FileManager.default.contentsOfDirectory(atPath:vault.root.path).isEmpty)
        #expect(throws:ComputeProblem.missing) { try vault.checked(model) }
    }

    @Test func changedDiskAvailabilityStopsBeforeWriting() throws {
        let vault = temporary(), model = profile()
        defer { discardTest(vault) }
        let reserve = machine().diskReserve
        #expect(throws:MacResources.Pause.storage) {
            let writer = try ModelWriter(vault:vault,model:model,diskReserve:reserve,
                                         freeBytes:{ _ in reserve + model.size - 1 })
            try writer.append(sample)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath:vault.root.path).isEmpty)
    }

    @Test func selectedOriginalSurvivesAndAlteredCopyFails() throws {
        let vault = temporary(), input = temporary(), model = profile()
        defer { discardTest(vault); discardTest(input) }
        try FileManager.default.createDirectory(at:input.root,withIntermediateDirectories:true)
        let path = input.root.appendingPathComponent("chosen.gguf")
        try sample.write(to:path)
        #expect(throws:ComputeProblem.aborted) { try ModelTransfer.copy(model,source:path,into:vault,confirmed:false,resources:machine()) }
        #expect(!FileManager.default.fileExists(atPath:vault.root.path))
        try ModelTransfer.copy(model,source:path,into:vault,confirmed:true,resources:machine())
        let copy = vault.root.appendingPathComponent(vault.name(model))
        try (Data(sample.dropLast()) + Data("Z".utf8)).write(to:copy,options:.atomic)
        #expect(throws:ComputeProblem.integrity) { try vault.checked(model) }
        try vault.remove(model,confirmed:true)
        #expect(try Data(contentsOf:path) == sample)
        let link = input.root.appendingPathComponent("link.gguf")
        try FileManager.default.createSymbolicLink(at:link,withDestinationURL:path)
        #expect(throws:ComputeProblem.integrity) { try ModelTransfer.copy(model,source:link,into:vault,confirmed:true,resources:machine()) }
        try FileManager.default.createSymbolicLink(at:copy,withDestinationURL:path)
        #expect(throws:ComputeProblem.integrity) { try vault.checked(model) }
        #expect(throws:ComputeProblem.integrity) { try vault.remove(model,confirmed:true) }
        #expect(try Data(contentsOf:path) == sample)
    }
}
