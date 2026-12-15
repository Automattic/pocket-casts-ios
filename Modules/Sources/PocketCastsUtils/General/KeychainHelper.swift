import Foundation

public class KeychainHelper {

    public enum KeychainError: Error {
        case status(OSStatus)
    }

    private let prefix = "au.com.shiftyjelly.podcasts."

    private static let shared = KeychainHelper()

    @discardableResult
    public class func save(string: String?, key: String, accessibility: CFTypeRef) -> Bool {
        KeychainHelper.shared.save(value: string, key: key, accessibility: accessibility)
    }

    @discardableResult
    public class func removeKey(_ key: String) -> Bool {
        // the accessibility flag is ignored on saving a nil value, so it's safe for this helper to put whatever in that field
        KeychainHelper.shared.save(value: nil, key: key, accessibility: kSecAttrAccessibleAfterFirstUnlock)
    }

    public class func string(for key: String) throws -> String? {
        try KeychainHelper.shared.string(for: key)
    }

    private func string(for key: String) throws -> String? {
        let fullKey = prefix + key

        #if targetEnvironment(macCatalyst) && DEBUG
        return MacPrototypeStore.shared.value(for: fullKey)
        #endif

        var query = createQuery()
        query[kSecAttrService as String] = fullKey

        var queryResult: AnyObject?
        let status = withUnsafeMutablePointer(to: &queryResult) {
            SecItemCopyMatching(query as CFDictionary, $0)
        }

        switch status {
        case errSecItemNotFound, errSecSuccess:
            ()
        default:
            FileLog.shared.addMessage("KeychainHelper: Failed to fetch \(key) osstatus: \(status)")
            throw KeychainError.status(status)
        }

        guard let data = queryResult as? Data else { return nil }

        return String(data: data, encoding: String.Encoding.utf8)
    }

    private func save(value: String?, key: String, accessibility: CFTypeRef) -> Bool {
        let fullKey = prefix + key

        #if targetEnvironment(macCatalyst) && DEBUG
        return MacPrototypeStore.shared.setValue(value, for: fullKey)
        #endif

        // If the value is nil, delete the item
        guard let value else {
            var query = createQuery()
            query[kSecAttrService as String] = fullKey
            let status = SecItemDelete(query as CFDictionary)

            return status == errSecSuccess
        }

        var saveParams = createService()
        saveParams[kSecAttrService as String] = fullKey
        saveParams[kSecAttrAccessible as String] = accessibility
        saveParams[kSecValueData as String] = value.data(using: String.Encoding.utf8)

        var status = SecItemAdd(saveParams as CFDictionary, nil)
        if status == errSecDuplicateItem {
            var query = createQuery()
            query[kSecAttrService as String] = fullKey
            status = SecItemDelete(query as CFDictionary)

            if status == errSecSuccess {
                status = SecItemAdd(saveParams as CFDictionary, nil)
            }
        }

        return status == errSecSuccess
    }

    private func createQuery() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecReturnData as String: kCFBooleanTrue as Any]
    }

    private func createService() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword]
    }
}

#if targetEnvironment(macCatalyst) && DEBUG
private final class MacPrototypeStore: @unchecked Sendable {
    static let shared = MacPrototypeStore()

    private let lock = NSLock()
    private let url = URL.applicationSupportDirectory.appending(path: "mac-prototype-keychain.plist")

    func value(for key: String) -> String? {
        lock.withLock { load()[key] }
    }

    func setValue(_ value: String?, for key: String) -> Bool {
        lock.withLock {
            var values = load()
            values[key] = value
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try PropertyListEncoder().encode(values).write(to: url, options: .atomic)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
                return true
            } catch {
                return false
            }
        }
    }

    private func load() -> [String: String] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return (try? PropertyListDecoder().decode([String: String].self, from: data)) ?? [:]
    }
}
#endif
