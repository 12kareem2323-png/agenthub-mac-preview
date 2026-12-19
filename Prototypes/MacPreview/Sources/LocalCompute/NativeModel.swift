import Foundation
import CInference

/// The object owns one C cancellation handle. Only the cancellation flag can
/// change from outside the worker. The C implementation uses atomics for it.
private final class WorkHandle:@unchecked Sendable {
    let ptr:OpaquePointer
    init() throws {
        guard let ptr = ah_new() else { throw ComputeProblem.resources }
        self.ptr = ptr
    }
    deinit { ah_release(ptr) }
    func cancel() { ah_cancel(ptr) }
}

public enum NativeModel {
    public static var available:Bool { ah_available() }

    /// Called on a background task after byte-for-byte model verification.
    static func run(file:FileHandle,model:ModelProfile,prompt:String,job:TextJob,
                    context:LocalContext,resources:MacResources,
                    overrunLimit:UInt64? = nil,seconds:Int32 = 120) async throws -> Suggestion {
        guard available else { throw ComputeProblem.unavailable }
        guard ModelProfile.catalogue.contains(model) else { throw ComputeProblem.integrity }
        if let reason = resources.runBlock(model) { throw reason }
        try Task.checkCancellation()
        let work = try WorkHandle()
        return try await withTaskCancellationHandler {
            var output = [CChar](repeating:0,count:4096)
            defer { _ = output.withUnsafeMutableBytes { $0.initializeMemory(as:UInt8.self,repeating:0) } }
            let count = prompt.withCString { input in
                ah_generate(work.ptr,file.fileDescriptor,input,Int32(prompt.utf8.count),job == .tags ? 64 : 144,
                            Int32(resources.threads),min(overrunLimit ?? model.budget,model.budget),
                            seconds,&output,4096)
            }
            try Task.checkCancellation()
            switch count {
            case Int32(AH_UNAVAILABLE): throw ComputeProblem.unavailable
            case Int32(AH_CANCELLED): throw ComputeProblem.aborted
            case Int32(AH_CAP): throw ComputeProblem.resources
            case Int32(AH_TIMEOUT): throw ComputeProblem.time
            case Int32(AH_INPUT): throw ComputeProblem.length
            case Int32(AH_LOAD): throw ComputeProblem.integrity
            case Int32(AH_BUSY): throw ComputeProblem.busy
            case 1...4096: break
            default: throw ComputeProblem.output
            }
            guard let raw = String(bytes:output.prefix(Int(count)).map({UInt8(bitPattern:$0)}),encoding:.utf8) else {
                throw ComputeProblem.output
            }
            let text = try job.checkedOutput(raw)
            return Suggestion(model:model,job:job,text:text,peakGrowth:ah_peak_growth(work.ptr),origin:context)
        } onCancel: {
            work.cancel()
        }
    }
}

public enum LocalStage:Equatable,Sendable {
    case downloading(TransferProgress), verifying(TransferProgress), processing

    /// Progress callbacks from the file queue are delivered as main actor
    /// tasks. A delayed update must not rewind the counter or hide inference.
    public func follows(_ other:LocalStage) -> Bool {
        switch (other,self) {
        case let (.downloading(old),.downloading(new)), let (.verifying(old),.verifying(new)):
            return old.total == new.total && old.bytes <= new.bytes
        case (.verifying,.processing): return true
        default: return false
        }
    }
}
public typealias LocalProgress = @Sendable (LocalStage) -> Void

/// One service per app process. Actor reentrancy never starts a second job.
public actor LocalService {
    public static let shared = LocalService(vault:.standard)
    let vault:ModelVault
    let resources:@Sendable () -> MacResources
    private var occupied = false
    init(vault:ModelVault,resources:@escaping @Sendable () -> MacResources = { .current() }) {
        self.vault = vault
        self.resources = resources
    }
    public func inventory() -> (installed:Set<String>,existing:Set<String>) { (vault.installed(),vault.existing()) }

    public func install(_ model:ModelProfile,from selectedFile:URL? = nil,confirmed:Bool,
                        progress:@escaping LocalProgress = {_ in}) async throws {
        guard confirmed else { throw ComputeProblem.aborted }
        try Task.checkCancellation()
        guard !occupied else { throw ComputeProblem.busy }
        guard NativeModel.available else { throw ComputeProblem.unavailable }
        guard ModelProfile.catalogue.contains(model) else { throw ComputeProblem.integrity }
        occupied = true
        defer { occupied = false }
        let vault = self.vault, resources = self.resources()
        if let file = selectedFile {
            let copy = Task.detached(priority:.utility) {
                try ModelTransfer.copy(model,source:file,into:vault,confirmed:confirmed,resources:resources) {
                    progress(.verifying($0))
                }
            }
            try await withTaskCancellationHandler(operation:{ try await copy.value },onCancel:{ copy.cancel() })
        } else {
            try await ModelTransfer.fetch(model,into:vault,confirmed:confirmed,resources:resources) {
                progress(.downloading($0))
            }
        }
    }

    public func remove(_ model:ModelProfile,confirmed:Bool) throws {
        guard confirmed else { throw ComputeProblem.aborted }
        try Task.checkCancellation()
        guard !occupied else { throw ComputeProblem.busy }
        guard ModelProfile.catalogue.contains(model) else { throw ComputeProblem.integrity }
        try vault.remove(model,confirmed:confirmed)
    }

    public func generate(model:ModelProfile,job:TextJob,note:String,in context:LocalContext,
                         cloud:CloudState,allowed:Bool,explicitLocal:Bool,
                         progress:@escaping LocalProgress = {_ in}) async throws -> Suggestion {
        try Task.checkCancellation()
        guard !occupied else { throw ComputeProblem.busy }
        guard allowed else { throw ComputeProblem.off }
        guard LocalRoute.plan(.text(job),cloud:cloud,allowed:allowed,explicitLocal:explicitLocal) == .local(job)
            else { throw ComputeProblem.blocked }
        guard NativeModel.available else { throw ComputeProblem.unavailable }
        guard ModelProfile.catalogue.contains(model) else { throw ComputeProblem.integrity }
        let prompt = try job.prompt(for:note)
        if let reason = resources().runBlock(model) { throw reason }
        occupied = true
        defer { occupied = false }
        let vault = self.vault, resources = self.resources
        let work = Task.detached(priority:.utility) {
            try Task.checkCancellation()
            let file = try vault.checked(model) { progress(.verifying($0)) }
            defer { try? file.close() }
            try Task.checkCancellation()
            progress(.processing)
            return try await NativeModel.run(file:file,model:model,prompt:prompt,job:job,
                                             context:context,resources:resources())
        }
        return try await withTaskCancellationHandler {
            let result = try await work.value
            try Task.checkCancellation()
            return result
        } onCancel: { work.cancel() }
    }
}
