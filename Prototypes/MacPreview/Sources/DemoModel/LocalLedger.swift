import Foundation
import Darwin

/// Only fixed names under the app's own private directory. Locks and renames
/// use directory descriptors. No file paths are accepted from a stored payload.
struct LocalLedger: Sendable {
    enum Kind: String, Sendable { case projects = "Shortcuts.json", accounts = "Accounts.json" }
    let root: URL
    let kind: Kind
    var name: String { kind.rawValue }
    let maxBytes = 4 * 1024 * 1024

    private func directory(create: Bool) throws -> Int32 {
        if create {
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true,
                                                    attributes:[.posixPermissions:0o700])
        }
        let d = open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        if d < 0 && errno == ENOENT && !create { return -1 }
        var info = stat()
        guard d >= 0, fstat(d,&info) == 0, info.st_uid == getuid(), info.st_mode & 0o077 == 0 else {
            if d >= 0 { close(d) }
            throw ShortcutProblem.saving
        }
        return d
    }

    func read() throws -> Data? {
        let dir = try directory(create:false)
        guard dir >= 0 else { return nil }
        defer { close(dir) }
        return try read(at:dir)
    }

    private func read(at dir:Int32,stage:String? = nil) throws -> Data? {
        let file = openat(dir,stage ?? name,O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        if file < 0 && errno == ENOENT { return nil }
        guard file >= 0 else { throw ShortcutProblem.malformed }
        defer { close(file) }
        var info = stat()
        guard fstat(file,&info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1,
              info.st_uid == getuid(), info.st_mode & 0o077 == 0,
              info.st_size > 0, info.st_size <= maxBytes else { throw ShortcutProblem.malformed }
        let stream = FileHandle(fileDescriptor:file,closeOnDealloc:false)
        var raw = Data()
        while let part = try stream.read(upToCount:min(65_536,maxBytes + 1 - raw.count)), !part.isEmpty {
            raw += part
            guard raw.count <= maxBytes else { throw ShortcutProblem.malformed }
        }
        guard raw.count == info.st_size else { throw ShortcutProblem.malformed }
        return raw
    }

    func replace<T>(beforeRename: @Sendable () throws -> Void = {},
                    _ prepare: (Data?) throws -> (Data,T)) throws -> T {
        let dir = try directory(create:true)
        defer { close(dir) }
        guard flock(dir, LOCK_EX | LOCK_NB) == 0 else { throw ShortcutProblem.stale }
        defer { _ = flock(dir,LOCK_UN) }
        let current = try read(at:dir)
        let (bytes,value) = try prepare(current)
        guard bytes.count <= maxBytes else { throw ShortcutProblem.limit }
        let temp = "writing-" + UUID().uuidString
        let fd = openat(dir,temp,O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC,0o600)
        guard fd >= 0 else { throw ShortcutProblem.saving }
        func ownsStage() -> Bool {
            var opened = stat(), named = stat()
            return fstat(fd,&opened) == 0 && fstatat(dir,temp,&named,AT_SYMLINK_NOFOLLOW) == 0
                && opened.st_dev == named.st_dev && opened.st_ino == named.st_ino
        }
        var published = false
        defer {
            // Never delete a replacement or sweep up another writer’s temporary files.
            if !published && ownsStage() { unlinkat(dir,temp,0) }
            close(fd)
        }
        // A partial stage is never treated as a saved list, even after a process crash.
        let stream = FileHandle(fileDescriptor:fd,closeOnDealloc:false)
        try stream.write(contentsOf:bytes)
        guard fsync(fd) == 0 else { throw ShortcutProblem.saving }
        try beforeRename()
        guard ownsStage(), try read(at:dir,stage:temp) == bytes,
              try read(at:dir) == current, ownsStage() else { throw ShortcutProblem.stale }
        guard renameat(dir,temp,dir,name) == 0 else { throw ShortcutProblem.saving }
        published = true
        _ = fsync(dir)
        return value
    }
}
