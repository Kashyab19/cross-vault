import Foundation

/// The key hierarchy that powers zero-knowledge storage + durable recovery.
///
/// ```
///   passphrase --KDF(salt)--> MasterKey ---wrap--\
///                                                 >--- DEK --- encrypts every record
///   recoveryKey ----------------------------wrap-/
/// ```
///
/// The **DEK** (Data Encryption Key) encrypts all vault records and is itself NEVER
/// stored in plaintext. It is wrapped twice — once by the passphrase-derived MasterKey,
/// once by the recovery key. Either path can recover the DEK, which means:
///   • Forgetting the passphrase is survivable (use the recovery key).
///   • Changing the passphrase only re-wraps the DEK — records are never re-encrypted.
///
/// This whole struct is safe to sync to the cloud: it contains only ciphertext + a salt.
public struct KeyEnvelope: Codable, Equatable {
    /// Salt for deriving the MasterKey from the passphrase.
    public var passphraseSalt: Data
    /// DEK wrapped (AES-GCM) by the passphrase-derived MasterKey.
    public var dekWrappedByPassphrase: Data
    /// DEK wrapped (AES-GCM) by the recovery key.
    public var dekWrappedByRecovery: Data

    public init(passphraseSalt: Data, dekWrappedByPassphrase: Data, dekWrappedByRecovery: Data) {
        self.passphraseSalt = passphraseSalt
        self.dekWrappedByPassphrase = dekWrappedByPassphrase
        self.dekWrappedByRecovery = dekWrappedByRecovery
    }
}

/// Result of first-time setup: the envelope to persist, plus the recovery key to show
/// the user ONCE (never stored by us in plaintext).
public struct EnrollmentResult {
    public let envelope: KeyEnvelope
    /// 32 random bytes the user saves offline. We only ever store its *wrapped* output.
    public let recoveryKey: Data
}

public struct KeyManager {
    let kdf: KeyDeriving
    let crypto: VaultCrypto

    public init(kdf: KeyDeriving = PBKDF2KeyDeriver(), crypto: VaultCrypto = VaultCrypto()) {
        self.kdf = kdf
        self.crypto = crypto
    }

    /// First-time setup: mint a DEK, wrap it under both the passphrase and a new recovery key.
    public func enroll(passphrase: String) throws -> EnrollmentResult {
        let dek = RandomBytes.generate(32)
        let salt = RandomBytes.generate(16)
        let recoveryKey = RandomBytes.generate(32)

        let masterKey = try kdf.deriveKey(passphrase: passphrase, salt: salt)
        let wrappedByPass = try crypto.encrypt(dek, dek: masterKey)
        let wrappedByRecovery = try crypto.encrypt(dek, dek: recoveryKey)

        let envelope = KeyEnvelope(
            passphraseSalt: salt,
            dekWrappedByPassphrase: wrappedByPass,
            dekWrappedByRecovery: wrappedByRecovery
        )
        return EnrollmentResult(envelope: envelope, recoveryKey: recoveryKey)
    }

    /// Unlock the DEK with the passphrase. Wrong passphrase fails closed (GCM auth).
    public func unlock(passphrase: String, envelope: KeyEnvelope) throws -> Data {
        let masterKey = try kdf.deriveKey(passphrase: passphrase, salt: envelope.passphraseSalt)
        do {
            return try crypto.decrypt(envelope.dekWrappedByPassphrase, dek: masterKey)
        } catch {
            throw CryptoError.decryptionFailed
        }
    }

    /// Unlock the DEK with the recovery key (passphrase forgotten / new device).
    public func unlock(recoveryKey: Data, envelope: KeyEnvelope) throws -> Data {
        guard recoveryKey.count == 32 else { throw CryptoError.invalidKeyLength }
        do {
            return try crypto.decrypt(envelope.dekWrappedByRecovery, dek: recoveryKey)
        } catch {
            throw CryptoError.noRecoveryPathMatched
        }
    }

    /// Change the passphrase by re-wrapping the existing DEK. Records are untouched.
    public func changePassphrase(old: String, new: String, envelope: KeyEnvelope) throws -> KeyEnvelope {
        let dek = try unlock(passphrase: old, envelope: envelope)
        let newSalt = RandomBytes.generate(16)
        let newMasterKey = try kdf.deriveKey(passphrase: new, salt: newSalt)
        let rewrapped = try crypto.encrypt(dek, dek: newMasterKey)

        var updated = envelope
        updated.passphraseSalt = newSalt
        updated.dekWrappedByPassphrase = rewrapped
        // recovery wrapping is unchanged — same DEK, same recovery key still works.
        return updated
    }
}
