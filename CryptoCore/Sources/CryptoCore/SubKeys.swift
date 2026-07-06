import Foundation
import CryptoKit

/// Two independent purpose-bound keys derived from the DEK via HKDF-SHA256.
///
///   • `meta`   — decrypts browse data (title, bank, last-4, expiry…). Held in memory after unlock.
///   • `secret` — decrypts sensitive values + photos. NEVER held in memory; derived just-in-time
///                from the biometric-released DEK at the moment of a reveal, then dropped.
///
/// Domain separation (`info`) means the meta key can never decrypt secret blobs and vice-versa,
/// so the browse-time key in memory is useless against the encrypted secrets.
public enum KeyScope: String {
    case meta
    case secret
}

public enum SubKeys {
    public static func derive(fromDEK dek: Data, scope: KeyScope) -> Data {
        let ikm = SymmetricKey(data: dek)
        let derived = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: ikm,
            info: Data(scope.rawValue.utf8),
            outputByteCount: 32
        )
        return derived.withUnsafeBytes { Data($0) }
    }
}
