import Foundation
import CryptoKit

/// AES-256-GCM authenticated encryption for vault records.
///
/// Every record is encrypted with the **Data Encryption Key (DEK)** using a fresh
/// random nonce. GCM's authentication tag means any tampering (a flipped byte in the
/// cloud) is detected on decrypt and fails closed.
public struct VaultCrypto {

    public init() {}

    /// Encrypt plaintext with the DEK. Returns the combined GCM blob (nonce || ciphertext || tag).
    public func encrypt(_ plaintext: Data, dek: Data) throws -> Data {
        guard dek.count == 32 else { throw CryptoError.invalidKeyLength }
        let key = SymmetricKey(data: dek)
        do {
            let sealed = try AES.GCM.seal(plaintext, using: key)
            guard let combined = sealed.combined else { throw CryptoError.encryptionFailed }
            return combined
        } catch {
            throw CryptoError.encryptionFailed
        }
    }

    /// Decrypt a combined GCM blob with the DEK. Throws if the data was tampered with.
    public func decrypt(_ blob: Data, dek: Data) throws -> Data {
        guard dek.count == 32 else { throw CryptoError.invalidKeyLength }
        let key = SymmetricKey(data: dek)
        do {
            let box = try AES.GCM.SealedBox(combined: blob)
            return try AES.GCM.open(box, using: key)
        } catch {
            throw CryptoError.decryptionFailed
        }
    }
}

public enum RandomBytes {
    /// Cryptographically secure random data of the given length.
    public static func generate(_ count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return Data(bytes)
    }
}
