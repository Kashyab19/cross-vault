import Foundation

/// One encrypted record as it travels to/from the cloud. The backend sees ONLY this —
/// an id, an opaque ciphertext blob, and a version for conflict handling. No plaintext,
/// no field names, nothing.
public struct EncryptedRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var ciphertext: Data
    public var version: Int
    public init(id: UUID, ciphertext: Data, version: Int) {
        self.id = id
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
