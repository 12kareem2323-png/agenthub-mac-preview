import Foundation
import CryptoKit
import Darwin
#if SWIFT_PACKAGE
import RequestCore
#endif

/// The sole persistence boundary for mobile work. No Codable conformance on
/// accounts, requests or the companion model. Every launch creates new IDs.
struct NameList:Codable,Equatable,Sendable {
    struct Account:Codable,Equatable,Sendable {
        let name:String
        let projects:[String]
    }
    let accounts:[Account]
    let version:Int

    init(accounts:[Account]) {
        version = 1
        self.accounts = accounts
    }

    func encoded() throws(NameFileProblem) -> Data {
        guard version == 1, (2...32).contains(accounts.count),
              accounts[0].name == "Personal", accounts[1].name == "Study" else { throw .invalid }
        var labels = [String]()
        for row in accounts {
            guard let checked = try? CompanionModel.validatedLabels(row.name,existing:labels),
                  checked.count == 1, checked[0].utf8.elementsEqual(row.name.utf8),
                  row.projects.count <= ProjectNames.limit else { throw .invalid }
            labels.append(row.name)
            if !row.projects.isEmpty {
                let text = row.projects.joined(separator:"\n")
                guard let validated = try? ProjectNames.propose(text,existing:[]),
                      validated.count == row.projects.count,
                      zip(validated,row.projects).allSatisfy({ $0.utf8.elementsEqual($1.utf8) }) else { throw .invalid }
            }
        }
        guard !CompanionModel.couldBePhrase(labels.dropFirst(2).flatMap { $0.split(whereSeparator:\.isWhitespace) })
            else { throw .invalid }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys,.withoutEscapingSlashes]
        guard let data = try? encoder.encode(self), data.count <= NameFile.limit - 64 else { throw .invalid }
        return data
    }

    static func decode(_ data:Data) throws(NameFileProblem) -> Self {
        guard data.count <= NameFile.limit, let list = try? JSONDecoder().decode(Self.self,from:data),
              try list.encoded() == data else { throw .invalid }
        return list
    }
}

enum NameFileProblem:Error,Equatable { case unavailable, invalid, changed }

protocol NameFileKey:Sendable {
    func key(create:Bool) throws -> SymmetricKey
    func removeKey() throws
}

/// One writer in the single-scene app. Read and compare the last encrypted
/// version before replacement. A failed read cannot become a fresh empty list.
actor NameFile {
    static let filename = "Names.v1"
    static let context = Data("AgentHub local names v1".utf8)
    static let limit = 512 * 1024
    private let root:URL
    private var file:URL { root.appendingPathComponent(Self.filename) }
    private var stage:URL { root.appendingPathComponent("Names.pending") }
    private let key:any NameFileKey
    private var last:Data?
    private var loaded = false
    private var inspected = false

    init(root:URL,key:any NameFileKey) {
        self.root = root
        self.key = key
    }

    func read() throws(NameFileProblem) -> NameList? {
        loaded = false
        inspected = false
        do {
            last = try current()
            inspected = true
            guard let last else {
                // A first save can be interrupted before rename. The private
                // staging file is not consent to restore or discard anything.
                // Keep it out of the UI and offer explicit removal.
                var info = stat()
                guard lstat(stage.path,&info) != 0, errno == ENOENT else {
                    throw NameFileProblem.unavailable
                }
                loaded = true
                return nil
            }
            let plain = try AES.GCM.open(AES.GCM.SealedBox(combined:last),using:key.key(create:false),
                                         authenticating:Self.context)
            let names = try NameList.decode(plain)
            loaded = true
            return names
        } catch { throw .unavailable }
    }

    func save(_ list:NameList) throws(NameFileProblem) {
        guard loaded else { throw .changed }
        let plain = try list.encoded()
        do {
            guard try current() == last else { throw NameFileProblem.changed }
            let secret = try key.key(create:last == nil)
            guard let encrypted = try AES.GCM.seal(plain,using:secret,authenticating:Self.context).combined,
                  encrypted.count <= Self.limit else { throw NameFileProblem.unavailable }
            _ = try directory(create:true)
            try protect(root)
            // A crash may have left a sealed staging file. Never read it as
            // committed state or follow a link placed under this filename.
            try removeRegular(stage)
            #if os(iOS)
            try encrypted.write(to:stage,options:[.withoutOverwriting,.completeFileProtection])
            #else
            try encrypted.write(to:stage,options:.withoutOverwriting)
            #endif
            defer { try? removeRegular(stage) }
            try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:stage.path)
            try protect(stage)
            guard try boundedRead(stage) == encrypted, try current() == last else { throw NameFileProblem.changed }
            guard rename(stage.path,file.path) == 0 else { throw NameFileProblem.unavailable }
            last = encrypted
            try protect(file)
            guard try current() == encrypted else { throw NameFileProblem.unavailable }
        } catch NameFileProblem.changed { throw .changed }
        catch { throw .unavailable }
    }

    /// Called only after the user confirms forgetting this device's saved list.
    /// The rest of Application Support, other Keychain items and live drafts are untouched.
    func forget() throws(NameFileProblem) {
        guard inspected else { throw .changed }
        do {
            guard try current() == last else { throw NameFileProblem.changed }
            if try directory(create:false) {
                try removeRegular(stage)
                try removeRegular(file)
                last = nil
            }
            try key.removeKey()
            loaded = true
        } catch NameFileProblem.changed { throw .changed }
        catch { throw .unavailable }
    }

    private func current() throws -> Data? {
        guard try directory(create:false) else { return nil }
        return try boundedRead(file)
    }

    private func directory(create:Bool) throws -> Bool {
        var info = stat()
        if lstat(root.path,&info) != 0 {
            guard errno == ENOENT else { throw NameFileProblem.unavailable }
            if !create { return false }
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true,
                                                   attributes:[.posixPermissions:0o700])
            guard lstat(root.path,&info) == 0 else { throw NameFileProblem.unavailable }
        }
        guard info.st_mode & S_IFMT == S_IFDIR, info.st_uid == getuid(),
              info.st_mode & 0o077 == 0 else { throw NameFileProblem.unavailable }
        return true
    }

    private func boundedRead(_ url:URL) throws -> Data? {
        let fd = open(url.path,O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        if fd < 0 && errno == ENOENT { return nil }
        guard fd >= 0 else { throw NameFileProblem.unavailable }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd,&info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(),
              info.st_nlink == 1, info.st_size <= Self.limit else { throw NameFileProblem.unavailable }
        let input = FileHandle(fileDescriptor:fd,closeOnDealloc:false)
        var result = Data()
        while let block = try input.read(upToCount:min(65536,Self.limit + 1 - result.count)),!block.isEmpty {
            result += block
            guard result.count <= Self.limit else { throw NameFileProblem.unavailable }
        }
        guard result.count == info.st_size else { throw NameFileProblem.unavailable }
        return result
    }

    private func removeRegular(_ url:URL) throws {
        var info = stat()
        if lstat(url.path,&info) != 0 {
            if errno == ENOENT { return }
            throw NameFileProblem.unavailable
        }
        guard info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(),
              info.st_nlink == 1, unlink(url.path) == 0 else { throw NameFileProblem.unavailable }
    }

    private func protect(_ item:URL) throws {
        #if os(iOS)
        try FileManager.default.setAttributes([.protectionKey:FileProtectionType.complete],ofItemAtPath:item.path)
        var url = item
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
        url.removeAllCachedResourceValues()
        guard try url.resourceValues(forKeys:[.isExcludedFromBackupKey]).isExcludedFromBackup == true else {
            throw NameFileProblem.unavailable
        }
        #if !targetEnvironment(simulator)
        let attrs = try FileManager.default.attributesOfItem(atPath:url.path)
        guard attrs[.protectionKey] as? FileProtectionType == .complete else { throw NameFileProblem.unavailable }
        #endif
        #endif
    }
}
