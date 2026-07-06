import Foundation
import CryptoCore

/// Orchestrates the vault with **just-in-time secret decryption**:
///  • After unlock, only the **meta key** is held in memory — enough to browse, never to read secrets.
///  • Each item is stored as two blobs: `meta` (browse) and `secret` (sensitive values + photos),
///    encrypted with different subkeys.
///  • Reading or writing a secret requires the **DEK** (released by the Secure Enclave per biometric),
///    which the app passes in transiently; the secret key is derived, used, and dropped within the call.
public actor VaultRepository {
    private let backend: SyncBackend
    private let keyManager: KeyManager
    private let crypto = VaultCrypto()
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    /// In-memory after unlock. Decrypts browse data only — cannot decrypt secrets.
    private var metaKey: Data?

    public init(backend: SyncBackend, keyManager: KeyManager = KeyManager()) {
        self.backend = backend
        self.keyManager = keyManager
    }

    public var isUnlocked: Bool { metaKey != nil }

    // MARK: - Setup / unlock (return the DEK so the app can store it in the Secure Enclave)

    public func enroll(passphrase: String) async throws -> (dek: Data, recoveryKey: Data) {
        let result = try keyManager.enroll(passphrase: passphrase)
        try await backend.saveEnvelope(try encoder.encode(result.envelope))
        let dek = try keyManager.unlock(passphrase: passphrase, envelope: result.envelope)
        metaKey = SubKeys.derive(fromDEK: dek, scope: .meta)
        return (dek, result.recoveryKey)
    }

    public func unlock(passphrase: String) async throws -> Data {
        let envelope = try await loadEnvelope()
        let dek = try keyManager.unlock(passphrase: passphrase, envelope: envelope)
        metaKey = SubKeys.derive(fromDEK: dek, scope: .meta)
        try await migrateLegacyRecords(dek: dek)
        return dek
    }

    public func unlock(recoveryKey: Data) async throws -> Data {
        let envelope = try await loadEnvelope()
        let dek = try keyManager.unlock(recoveryKey: recoveryKey, envelope: envelope)
        metaKey = SubKeys.derive(fromDEK: dek, scope: .meta)
        try await migrateLegacyRecords(dek: dek)
        return dek
    }

    /// Quick unlock from a biometric-released DEK (the app already holds it from the Keychain).
    public func unlock(dek: Data) async throws {
        metaKey = SubKeys.derive(fromDEK: dek, scope: .meta)
        try await migrateLegacyRecords(dek: dek)
    }

    public func lock() { metaKey = nil }

    private func loadEnvelope() async throws -> KeyEnvelope {
        guard let data = try await backend.loadEnvelope() else { throw VaultError.notEnrolled }
        return try decoder.decode(KeyEnvelope.self, from: data)
    }

    // MARK: - Browse (meta only)

    public func allItems() async throws -> [Item] {
        guard let metaKey else { throw VaultError.locked }
        let records = try await backend.fetchAll()
        return records.compactMap { record in
            guard let meta = record.meta,
                  let plaintext = try? crypto.decrypt(meta, dek: metaKey),
                  let item = try? decoder.decode(Item.self, from: plaintext) else { return nil }
            return item
        }
    }

    // MARK: - Secrets (just-in-time; require the DEK)

    public func revealSecret(id: UUID, dek: Data) async throws -> ItemSecret {
        let secretKey = SubKeys.derive(fromDEK: dek, scope: .secret)
        guard let record = try await backend.fetchAll().first(where: { $0.id == id }),
              let blob = record.secret else {
            return ItemSecret(id: id)
        }
        let plaintext = try crypto.decrypt(blob, dek: secretKey)
        return try decoder.decode(ItemSecret.self, from: plaintext)
    }

    public func save(item: Item, secret: ItemSecret, dek: Data) async throws {
        guard let metaKey else { throw VaultError.locked }
        let secretKey = SubKeys.derive(fromDEK: dek, scope: .secret)

        let metaItem = Self.meta(from: item, secret: secret)
        let metaBlob = try crypto.encrypt(try encoder.encode(metaItem), dek: metaKey)
        let secretBlob = try crypto.encrypt(try encoder.encode(secret), dek: secretKey)
        try await backend.upsert(EncryptedRecord(id: item.id, meta: metaBlob, secret: secretBlob, version: 2))
    }

    /// Update browse-only fields (archive, order, color, expiry) WITHOUT touching the secret blob.
    /// Needs only the in-memory meta key — no DEK, no biometric.
    public func updateMeta(_ item: Item) async throws {
        guard let metaKey else { throw VaultError.locked }
        let existing = try await backend.fetchAll().first { $0.id == item.id }
        let metaBlob = try crypto.encrypt(try encoder.encode(item), dek: metaKey)
        try await backend.upsert(EncryptedRecord(id: item.id, meta: metaBlob,
                                                 secret: existing?.secret, version: 2))
    }

    public func delete(id: UUID) async throws {
        try await backend.delete(id: id)
    }

    // MARK: - Helpers

    /// Build the browse copy: blank every sensitive value, set image flags + last-4 from the secret.
    static func meta(from item: Item, secret: ItemSecret) -> Item {
        var m = item
        m.fields = item.fields.map { f in
            f.sensitive ? Item.Field(label: f.label, value: "", sensitive: true) : f
        }
        m.hasFrontImage = secret.frontImage != nil
        m.hasBackImage = secret.backImage != nil
        m.last4 = Self.last4(from: secret.values)
        return m
    }

    public static func last4(from values: [String: String]) -> String? {
        guard let number = values.first(where: { $0.key.lowercased().contains("number") })?.value else { return nil }
        let digits = number.filter(\.isNumber)
        return digits.count >= 4 ? String(digits.suffix(4)) : nil
    }

    // MARK: - Migration from the legacy single-blob format

    private func migrateLegacyRecords(dek: Data) async throws {
        let records = try await backend.fetchAll()
        let legacy = records.filter { $0.ciphertext != nil && $0.meta == nil }
        guard !legacy.isEmpty else { return }

        let metaKey = SubKeys.derive(fromDEK: dek, scope: .meta)
        let secretKey = SubKeys.derive(fromDEK: dek, scope: .secret)

        for record in legacy {
            guard let ct = record.ciphertext,
                  let plaintext = try? crypto.decrypt(ct, dek: dek),
                  let old = try? decoder.decode(LegacyItem.self, from: plaintext) else { continue }

            let secret = ItemSecret(
                id: old.id,
                values: Dictionary(uniqueKeysWithValues: old.fields.filter(\.sensitive).map { ($0.label, $0.value) }),
                frontImage: old.frontImage,
                backImage: old.backImage
            )
            let browse = Item(
                id: old.id, title: old.title, category: old.category, country: old.country,
                fields: old.fields, skin: old.skin, createdAt: old.createdAt, updatedAt: old.updatedAt,
                order: old.order, archived: old.archived, expiry: old.expiry
            )
            let metaItem = Self.meta(from: browse, secret: secret)
            let metaBlob = try crypto.encrypt(try encoder.encode(metaItem), dek: metaKey)
            let secretBlob = try crypto.encrypt(try encoder.encode(secret), dek: secretKey)
            try await backend.upsert(EncryptedRecord(id: old.id, meta: metaBlob, secret: secretBlob, version: 2))
        }
    }
}

/// Mirrors the pre-split `Item` so legacy encrypted blobs can be decoded during migration.
private struct LegacyItem: Codable {
    var id: UUID
    var title: String
    var category: Item.Category
    var country: Item.Country
    var fields: [Item.Field]
    var skin: Item.Skin
    var createdAt: Date
    var updatedAt: Date
    var order: Int?
    var archived: Bool?
    var frontImage: Data?
    var backImage: Data?
    var expiry: Date?
}

public enum VaultError: Error, Equatable {
    case locked
    case notEnrolled
}
