import Foundation
import CommonCrypto

/// Derives a symmetric key from a human passphrase.
///
/// NOTE: This uses PBKDF2-HMAC-SHA256 as a portable, dependency-free baseline so the
/// security spike builds and tests headlessly today. Before shipping, swap the
/// implementation behind `KeyDeriving` for **Argon2id** (memory-hard, GPU-resistant)
/// via libsodium. The rest of the system depends only on the `KeyDeriving` protocol,
/// so the swap is local to this file.
public protocol KeyDeriving {
    func deriveKey(passphrase: String, salt: Data) throws -> Data
}

public struct PBKDF2KeyDeriver: KeyDeriving {
    /// High iteration count; tune to ~250ms on target device. Argon2id will replace this.
    public let iterations: Int
    public let keyLength: Int

    public init(iterations: Int = 310_000, keyLength: Int = 32) {
        self.iterations = iterations
        self.keyLength = keyLength
    }

    public func deriveKey(passphrase: String, salt: Data) throws -> Data {
        let passphraseData = Array(passphrase.utf8)
        var derived = [UInt8](repeating: 0, count: keyLength)

        let status = salt.withUnsafeBytes { saltBytes -> Int32 in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                passphrase, passphraseData.count,
                saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                UInt32(iterations),
                &derived, keyLength
            )
        }
        guard status == kCCSuccess else {
            throw CryptoError.keyDerivationFailed(status: Int(status))
        }
        return Data(derived)
    }
}
