import Foundation
import Security
import LocalAuthentication

/// Stores the vault's data key in the iOS Keychain, protected by the Secure Enclave's
/// biometric gate. The key is released only after a successful Face ID / Touch ID match,
/// and the entry is invalidated automatically if the user's biometric set changes
/// (`.biometryCurrentSet`). This is what makes day-to-day unlock "just a glance."
enum KeychainKeyStore {
    private static let service = "com.kashyabmurali.crossvault.sessionkey"
    private static let account = "vault-dek"

    enum KeychainError: Error { case unexpolicy, storeFailed(OSStatus), notFound }

    /// Save the data key behind a biometric access control. Replaces any existing entry.
    /// Falls back to a device-only (non-biometric) item if biometric ACL is unavailable
    /// (e.g. the Simulator with no enrolled biometrics) so development still works.
    static func save(_ key: Data) throws {
        delete() // idempotent

        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: key,
        ]
        if let access = SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, .biometryCurrentSet, nil
        ) {
            query[kSecAttrAccessControl as String] = access
        }

        var status = SecItemAdd(query as CFDictionary, nil)
        if status != errSecSuccess {
            // Fallback: no biometric ACL (dev/simulator). Still device-only at rest.
            query.removeValue(forKey: kSecAttrAccessControl as String)
            query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            delete()
            status = SecItemAdd(query as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError.storeFailed(status) }
    }

    /// Read the data key. Triggers the system biometric prompt with the given reason.
    static func load(reason: String) throws -> Data {
        let context = LAContext()
        context.localizedReason = reason

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecUseAuthenticationContext as String: context,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            throw KeychainError.notFound
        }
        return data
    }

    /// Whether a biometric-protected key exists (without triggering a prompt).
    static func exists() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: false,
            kSecUseAuthenticationUI as String: kSecUseAuthenticationUISkip,
        ]
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        // errSecInteractionNotAllowed means it exists but needs auth — still "exists".
        return status == errSecSuccess || status == errSecInteractionNotAllowed
    }

    @discardableResult
    static func delete() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        return SecItemDelete(query as CFDictionary) == errSecSuccess
    }
}
