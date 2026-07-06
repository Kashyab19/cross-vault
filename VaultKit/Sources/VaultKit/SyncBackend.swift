import Foundation

/// One encrypted record as it travels to/from the backend. The backend sees ONLY opaque
/// blobs: a `meta` blob (browse data) and a `secret` blob (sensitive values + photos),
/// encrypted with *different* keys. `ciphertext` is the legacy single-blob format, kept
/// optional so old records still decode and can be migrated to the split format.
public struct EncryptedRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var meta: Data?
    public var secret: Data?
    public var ciphertext: Data?   // legacy single-blob (pre-split)
    public var version: Int

    public init(id: UUID, meta: Data? = nil, secret: Data? = nil,
                ciphertext: Data? = nil, version: Int) {
        self.id = id
        self.meta = meta
        self.secret = secret
        self.ciphertext = ciphertext
        self.version = version
    }
}

/// The sync seam. `LocalFakeBackend` implements this today; a `CloudKitBackend`
/// implementing the SAME protocol drops in later with zero changes to the repository.
public protocol SyncBackend: Sendable {
    func upsert(_ record: EncryptedRecord) async throws
    func delete(id: UUID) async throws
    func fetchAll() async throws -> [EncryptedRecord]

    /// The key envelope (double-wrapped DEK + salt) is also synced — it is itself only
    /// ciphertext + salt, so it is safe to store in the same untrusted backend.
    func saveEnvelope(_ data: Data) async throws
    func loadEnvelope() async throws -> Data?
}
