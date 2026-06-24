import Foundation
import CryptoCore

/// Orchestrates the vault: turns plaintext `Item`s into encrypted records, stores them via
/// any `SyncBackend`, and decrypts on read. Holds the unlocked DEK in memory only.
///
/// The repository is backend-agnostic (LocalFakeBackend now, CloudKitBackend later) and
/// crypto is delegated to CryptoCore, so this file contains no key material handling beyond
/// keeping the unlocked DEK for the session.
public actor VaultRepository {
    private let backend: SyncBackend
    private let keyManager: KeyManager
    private let crypto = VaultCrypto()
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    /// In-memory only. Set on unlock, cleared on lock. Never persisted in plaintext.
    private var dek: Data?

    public init(backend: SyncBackend, keyManager: KeyManager = KeyManager()) {
        self.backend = backend
        self.keyManager = keyManager
    }

    public var isUnlocked: Bool { dek != nil }

    // MARK: - Setup / unlock

    /// First run: create the key envelope, store it in the backend, unlock the session.
    /// Returns the recovery key to show the user ONCE.
    public func enroll(passphrase: String) async throws -> Data {
        let result = try keyManager.enroll(passphrase: passphrase)
        try await backend.saveEnvelope(try encoder.encode(result.envelope))
        dek = try keyManager.unlock(passphrase: passphrase, envelope: result.envelope)
        return result.recoveryKey
    }

    public func unlock(passphrase: String) async throws {
        let envelope = try await loadEnvelope()
        dek = try keyManager.unlock(passphrase: passphrase, envelope: envelope)
    }

    public func unlock(recoveryKey: Data) async throws {
        let envelope = try await loadEnvelope()
        dek = try keyManager.unlock(recoveryKey: recoveryKey, envelope: envelope)
    }

    public func lock() {
        dek = nil
    }

    /// Unlock directly with a previously-stored data key (e.g. from the Keychain after Face ID).
    public func unlock(dek: Data) {
        self.dek = dek
    }

    /// The current session data key, for stashing in the Keychain behind biometrics.
    /// Returns nil when locked. Treat as highly sensitive — never persist in plaintext.
    public func exportSessionKey() -> Data? {
        dek
    }

    private func loadEnvelope() async throws -> KeyEnvelope {
        guard let data = try await backend.loadEnvelope() else { throw VaultError.notEnrolled }
        return try decoder.decode(KeyEnvelope.self, from: data)
    }

    // MARK: - Items

    public func save(_ item: Item) async throws {
        guard let dek else { throw VaultError.locked }
        let plaintext = try encoder.encode(item)
        let ciphertext = try crypto.encrypt(plaintext, dek: dek)
        try await backend.upsert(EncryptedRecord(id: item.id, ciphertext: ciphertext, version: 1))
    }

    public func delete(id: UUID) async throws {
        try await backend.delete(id: id)
    }

    /// Fetch and decrypt all items. Records that fail to decrypt are skipped (never crash).
    public func allItems() async throws -> [Item] {
        guard let dek else { throw VaultError.locked }
        let records = try await backend.fetchAll()
        return records.compactMap { record in
            guard let plaintext = try? crypto.decrypt(record.ciphertext, dek: dek),
                  let item = try? decoder.decode(Item.self, from: plaintext) else { return nil }
            return item
        }
    }
}

public enum VaultError: Error, Equatable {
    case locked
    case notEnrolled
}
