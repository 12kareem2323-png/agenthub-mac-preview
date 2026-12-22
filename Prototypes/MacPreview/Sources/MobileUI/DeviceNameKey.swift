#if os(iOS)
import Foundation
import Security
import CryptoKit

/// Device-only encryption secret. This item identifies the local name file,
/// never an OpenAI account. No access group or synchronisation is requested.
struct DeviceNameKey:NameFileKey {
    private var query:[String:Any] {
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:"com.karimeldamaty.AgentHub.local-names",
         kSecAttrAccount as String:"file-key-v1",
         kSecAttrSynchronizable as String:false]
    }

    func key(create:Bool) throws -> SymmetricKey {
        var lookup = query
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        lookup[kSecReturnData as String] = true
        lookup[kSecReturnAttributes as String] = true
        var result:CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary,&result)
        if status == errSecSuccess, let item = result as? [String:Any],
           let policy = item[kSecAttrAccessible as String] as? String,
           policy == (kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly as String),
           let bytes = item[kSecValueData as String] as? Data, bytes.count == 32 {
            return SymmetricKey(data:bytes)
        }
        guard status == errSecItemNotFound, create else { throw NameFileProblem.unavailable }
        var record = query
        record[kSecAttrAccessible as String] = kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly
        record[kSecValueData as String] = SymmetricKey(size:.bits256).withUnsafeBytes { Data($0) }
        guard SecItemAdd(record as CFDictionary,nil) == errSecSuccess else { throw NameFileProblem.unavailable }
        return try key(create:false)
    }

    func removeKey() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw NameFileProblem.unavailable }
    }
}

extension NameFile {
    static func onDevice() -> NameFile {
        NameFile(root:URL.applicationSupportDirectory.appendingPathComponent("AgentHubNames",isDirectory:true),
                 key:DeviceNameKey())
    }
}
#endif
