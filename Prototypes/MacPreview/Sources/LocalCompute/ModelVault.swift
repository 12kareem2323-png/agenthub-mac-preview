import Foundation
import CryptoKit
import Darwin

/// No request text, account or project identity is part of a transfer or a filename.
public struct TransferProgress:Sendable,Equatable {
    public let bytes,total:UInt64
    public init(bytes:UInt64,total:UInt64) { self.bytes = min(bytes,total); self.total = total }
    public var fraction:Double { Double(bytes)/Double(max(1,total)) }
}
public typealias ModelProgress = @Sendable (TransferProgress) -> Void

private struct Verifier {
    let model:ModelProfile
    private var hash = SHA256()
    private var header = Data()
    private(set) var count:UInt64 = 0
    init(_ model:ModelProfile) { self.model = model }

    mutating func consume(_ data:Data) throws {
        guard UInt64(data.count) <= model.size - count else { throw ComputeProblem.integrity }
        if header.count < 4 {
            header.append(contentsOf:data.prefix(4-header.count))
            if header.count == 4, header != Data("GGUF".utf8) { throw ComputeProblem.integrity }
        }
        hash.update(data:data)
        count += UInt64(data.count)
    }

    mutating func check() throws {
        guard count == model.size, header == Data("GGUF".utf8),
              hash.finalize().map({String(format:"%02x",$0)}).joined() == model.sha256
        else { throw ComputeProblem.integrity }
    }
}

/// App-owned directory. File operations are relative to an open directory descriptor.
private final class VaultDirectory {
    let fd:Int32
    init(_ root:URL,create:Bool) throws {
        guard root.isFileURL else { throw ComputeProblem.storage }
        if create {
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true,
                                                     attributes:[.posixPermissions:0o700])
        }
        let value = open(root.path,O_RDONLY|O_CLOEXEC|O_NOFOLLOW|O_DIRECTORY)
        guard value >= 0 else { throw create ? ComputeProblem.storage : ComputeProblem.missing }
        var info = stat()
        guard fstat(value,&info) == 0, info.st_uid == getuid(), (info.st_mode & 0o022) == 0 else {
            close(value)
            throw ComputeProblem.storage
        }
        fd = value
    }
    deinit { close(fd) }
}

struct ModelVault:Sendable {
    let root:URL
    static var standard:Self {
        let data = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
        return Self(root:data.appendingPathComponent("AgentHubLocalModels",isDirectory:true))
    }
    func name(_ model:ModelProfile) -> String { model.sha256 + ".gguf" }

    func existing() -> Set<String> {
        guard let dir = try? VaultDirectory(root,create:false) else { return [] }
        return Set(ModelProfile.catalogue.compactMap { model -> String? in
            var info = stat()
            guard fstatat(dir.fd,name(model),&info,AT_SYMLINK_NOFOLLOW) == 0, info.st_mode & S_IFMT == S_IFREG,
                  info.st_uid == getuid(), info.st_nlink == 1 else { return nil }
            return model.id
        })
    }

    func installed() -> Set<String> {
        Set(ModelProfile.catalogue.filter { model in
            (try? openModel(model)) != nil
        }.map(\.id))
    }

    private func openModel(_ model:ModelProfile) throws -> FileHandle {
        let dir = try VaultDirectory(root,create:false)
        let descriptor = openat(dir.fd,name(model),O_RDONLY|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK)
        guard descriptor >= 0 else { throw errno == ENOENT ? ComputeProblem.missing : ComputeProblem.integrity }
        let file = FileHandle(fileDescriptor:descriptor,closeOnDealloc:true)
        var info = stat()
        guard fstat(descriptor,&info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_uid == getuid(), info.st_nlink == 1, info.st_mode & 0o7777 == 0o400,
              info.st_size == Int64(model.size) else {
            throw ComputeProblem.integrity
        }
        return file
    }

    /// Hold the same descriptor for SHA-256 and inference. Never reopen by name in the engine.
    func checked(_ model:ModelProfile,progress:ModelProgress = {_ in}) throws -> FileHandle {
        let file = try openModel(model)
        try Self.verify(file,model:model,progress:progress)
        return file
    }

    static func verify(_ file:FileHandle,model:ModelProfile,progress:ModelProgress = {_ in}) throws {
        var before = stat(), after = stat()
        guard fstat(file.fileDescriptor,&before) == 0, before.st_mode & S_IFMT == S_IFREG,
              before.st_size == Int64(model.size) else { throw ComputeProblem.integrity }
        try file.seek(toOffset:0)
        _ = fcntl(file.fileDescriptor,F_NOCACHE,1)
        defer { _ = fcntl(file.fileDescriptor,F_NOCACHE,0) }
        var verifier = Verifier(model)
        var next:UInt64 = 0
        while true {
            try Task.checkCancellation()
            let finished = try autoreleasepool { () throws -> Bool in
                guard let data = try file.read(upToCount:1_048_576), !data.isEmpty else { return true }
                try verifier.consume(data)
                return false
            }
            if finished { break }
            if verifier.count >= next || verifier.count == model.size {
                progress(.init(bytes:verifier.count,total:model.size))
                next = verifier.count + max(1,model.size/150)
            }
        }
        try verifier.check()
        guard fstat(file.fileDescriptor,&after) == 0, before.st_size == after.st_size,
              before.st_ctimespec.tv_sec == after.st_ctimespec.tv_sec,
              before.st_ctimespec.tv_nsec == after.st_ctimespec.tv_nsec,
              before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec,
              before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec else { throw ComputeProblem.integrity }
        try file.seek(toOffset:0)
    }

    /// Only called after the person confirms removal of this exact app-owned copy.
    func remove(_ model:ModelProfile,confirmed:Bool) throws {
        guard confirmed else { throw ComputeProblem.aborted }
        try Task.checkCancellation()
        let dir = try VaultDirectory(root,create:false)
        var info = stat()
        guard fstatat(dir.fd,name(model),&info,AT_SYMLINK_NOFOLLOW) == 0,
              info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(), info.st_nlink == 1 else {
            throw ComputeProblem.integrity
        }
        try Task.checkCancellation()
        guard unlinkat(dir.fd,name(model),0) == 0 else { throw ComputeProblem.storage }
    }
}

/// Single-owner stream. The public catalogue pins every name, digest and length.
/// Failed transfers unlink only this writer's private, exclusively created temporary file.
final class ModelWriter {
    private let dir:VaultDirectory
    private let temporary:String
    private let destination:String
    private let file:FileHandle
    private var verifier:Verifier
    private var committed = false
    private var next:UInt64 = 0
    private let diskReserve:UInt64
    private let freeBytes:(Int32) -> UInt64?
    private var nextDiskCheck:UInt64 = 0
    private let progress:ModelProgress
    init(vault:ModelVault,model:ModelProfile,diskReserve:UInt64 = 4*gibibyte,
         freeBytes:@escaping (Int32) -> UInt64? = ModelWriter.volumeAvailable,
         progress:@escaping ModelProgress = {_ in}) throws {
        dir = try VaultDirectory(vault.root,create:true)
        destination = vault.name(model)
        temporary = UUID().uuidString + ".partial"
        var info = stat()
        guard fstatat(dir.fd,destination,&info,AT_SYMLINK_NOFOLLOW) != 0, errno == ENOENT else {
            throw ComputeProblem.exists
        }
        let fd = openat(dir.fd,temporary,O_WRONLY|O_CREAT|O_EXCL|O_CLOEXEC|O_NOFOLLOW,0o600)
        guard fd >= 0 else { throw ComputeProblem.storage }
        _ = fcntl(fd,F_NOCACHE,1)
        file = FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        verifier = Verifier(model)
        self.diskReserve = diskReserve
        self.freeBytes = freeBytes
        self.progress = progress
    }
    deinit {
        // A failed publication may mean the staging name has been replaced.
        // Never clean up a different file simply because it now has that name.
        if !committed, stagingInfo() != nil { unlinkat(dir.fd,temporary,0) }
    }
    private func stagingInfo() -> stat? {
        var a = stat(), b = stat()
        guard fstat(file.fileDescriptor,&a) == 0, fstatat(dir.fd,temporary,&b,AT_SYMLINK_NOFOLLOW) == 0,
              a.st_dev == b.st_dev, a.st_ino == b.st_ino else { return nil }
        return a
    }
    private static func volumeAvailable(_ fd:Int32) -> UInt64? {
        var volume = statfs()
        guard fstatfs(fd,&volume) == 0, volume.f_bsize > 0 else { return nil }
        let bytes = volume.f_bavail.multipliedReportingOverflow(by:UInt64(volume.f_bsize))
        return bytes.overflow ? nil : bytes.partialValue
    }
    private func checkSpace() throws {
        // A download can last hours. Sample the actual destination volume before
        // the first write, every 16 MiB, and once more before publication.
        guard let free = freeBytes(file.fileDescriptor), free >= diskReserve,
              free - diskReserve >= verifier.model.size - verifier.count else {
            throw MacResources.Pause.storage
        }
        nextDiskCheck = verifier.count + 16*mebibyte
    }
    func append(_ data:Data) throws {
        guard !committed else { throw ComputeProblem.exists }
        if verifier.count >= nextDiskCheck { try checkSpace() }
        try verifier.consume(data)
        do { try file.write(contentsOf:data) } catch { throw ComputeProblem.storage }
        if verifier.count >= next || verifier.count == verifier.model.size {
            progress(.init(bytes:verifier.count,total:verifier.model.size))
            next = verifier.count + max(1,verifier.model.size/250)
        }
    }
    func finish(cancelled:() -> Bool = { false }) throws {
        guard !committed else { throw ComputeProblem.exists }
        if cancelled() { throw CancellationError() }
        try verifier.check()
        try Task.checkCancellation()
        guard fchmod(file.fileDescriptor,0o400) == 0 else { throw ComputeProblem.storage }
        try file.synchronize()
        try checkSpace()
        guard let info = stagingInfo(), info.st_nlink == 1, info.st_mode & 0o7777 == 0o400,
              info.st_size == Int64(verifier.model.size) else { throw ComputeProblem.integrity }
        try Task.checkCancellation()
        if cancelled() { throw CancellationError() }
        guard renameatx_np(dir.fd,temporary,dir.fd,destination,UInt32(RENAME_EXCL)) == 0 else {
            throw errno == EEXIST ? ComputeProblem.exists : ComputeProblem.storage
        }
        committed = true
        try? file.close()
    }
}
