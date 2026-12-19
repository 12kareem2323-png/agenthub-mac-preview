import Darwin
import Foundation
import Security

/// Nothing in this file is a Shortcut, ProfileBook, log entry or view model.
/// The only persistent credential location is an app-specific, local Keychain item.
struct Credentials: Codable, Equatable, Sendable {
    let idToken,access:String
    let refresh:String?
    let expires:Date
    let scopes:Set<String>
    var hasPermission:Bool {
        scopes.contains(OpenAIEndpoints.permission) && scopes.contains("resource.invoke")
    }
}
struct Registration: Codable, Equatable, Sendable {
    let profile,host:UUID
    let client:String
    var subject,email:String?
    var credentials:Credentials?
    var planNoticeShown = false
    func check(profile id:UUID,host expectedHost:UUID) throws {
        guard profile == id, host == expectedHost, Authorization.issued(client),
              credentials == nil || subject?.isEmpty == false else { throw LoginProblem.keychain }
    }
}

protocol LoginStorage: Sendable {
    func read(_ key:String) throws -> Data?
    func save(_ data:Data, key:String, replacing:Bool) throws
    func lock() throws -> LoginLock?
}

final class LoginLock: Sendable {
    private let fd:Int32
    init() throws {
        let url = URL.applicationSupportDirectory.appending(path:"AgentHub Login",directoryHint:.isDirectory)
        try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let d = Darwin.open(url.path,O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        var info = stat()
        guard d >= 0, fstat(d,&info) == 0, info.st_uid == getuid(),
              info.st_mode & 0o077 == 0, flock(d,LOCK_EX | LOCK_NB) == 0 else {
            if d >= 0 { close(d) }
            throw LoginProblem.conflict
        }
        fd = d
    }
    deinit { _ = flock(fd,LOCK_UN); close(fd) }
}

struct TokenVault: LoginStorage {
    #if PREVIEW_QA
    private let service = "local.agenthub.karim.macpreview.fixture.v1"
    #else
    private let service = "local.agenthub.karim.macpreview.chatgpt.v1"
    #endif

    func lock() throws -> LoginLock? { try LoginLock() }

    // This ad-hoc preview uses the local login keychain. Data Protection
    // access groups require a provisioned team identity. No shared access group.
    private func query(_ key:String) -> [String:Any] {
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:service,
         kSecAttrAccount as String:key,
         kSecAttrSynchronizable as String:false]
    }

    func read(_ key:String) throws -> Data? {
        var lookup = query(key)
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        lookup[kSecReturnData as String] = true
        var output:CFTypeRef?
        let result = SecItemCopyMatching(lookup as CFDictionary,&output)
        if result == errSecItemNotFound { return nil }
        guard result == errSecSuccess, let bytes = output as? Data, (1...200_000).contains(bytes.count)
        else { throw LoginProblem.keychain }
        return bytes
    }

    func save(_ data:Data,key:String,replacing:Bool) throws {
        guard (1...200_000).contains(data.count) else { throw LoginProblem.keychain }
        var item = query(key)
        let result:OSStatus
        if replacing {
            result = SecItemUpdate(item as CFDictionary,[kSecValueData as String:data] as CFDictionary)
        } else {
            item[kSecAttrLabel as String] = "AgentHub · ChatGPT"
            item[kSecValueData as String] = data
            result = SecItemAdd(item as CFDictionary,nil)
        }
        guard result == errSecSuccess else { throw LoginProblem.keychain }
    }

    #if PREVIEW_QA
    // The fixture has no credentials. QA uses a different signing identifier and service.
    func roundTripFixture() throws -> Bool {
        let key = "check-" + UUID().uuidString
        let first = Data(repeating:42,count:12_288)
        try save(first,key:key,replacing:false)
        defer { SecItemDelete(query(key) as CFDictionary) }
        guard try read(key) == first else { return false }
        let second = Data("empty fixture".utf8)
        try save(second,key:key,replacing:true)
        return try read(key) == second
    }
    #endif
}

extension LoginStorage {
    func currentHost(create:Bool) throws -> UUID? {
        let key = "host"
        if let data = try read(key) {
            guard let id = UUID(uuidString:String(decoding:data,as:UTF8.self)) else { throw LoginProblem.keychain }
            return id
        }
        guard create else { return nil }
        let id = UUID()
        try save(Data(id.uuidString.utf8),key:key,replacing:false)
        return id
    }

    func lookup(profile:UUID,host:UUID) throws -> Registration? {
        guard let stored = try read(profile.uuidString) else { return nil }
        guard let record = try? JSONDecoder().decode(Registration.self,from:stored) else { throw LoginProblem.keychain }
        try record.check(profile:profile,host:host)
        return record
    }

    /// Credentials rotate in one Keychain operation. Never retain historical
    /// secrets in backups. A failed replacement leaves the previous item intact.
    func commit(_ next:Registration, prior:Registration?) throws {
        guard try lookup(profile:next.profile,host:next.host) == prior,
              prior == nil || (prior?.client == next.client && (prior?.subject == nil || prior?.subject == next.subject))
        else { throw LoginProblem.conflict }
        try next.check(profile:next.profile,host:next.host)
        let data = try JSONEncoder().encode(next)
        try save(data,key:next.profile.uuidString,replacing:prior != nil)
    }
}
