import Foundation

/// A stand-in for CloudKit that keeps encrypted records in memory (optionally mirrored
/// to a file). Lets the whole app build, run, and be tested today. Because it only ever
/// holds `EncryptedRecord` blobs, it faithfully models the zero-knowledge contract:
/// even this backend can't read your data.
public actor LocalFakeBackend: SyncBackend {
    private var records: [UUID: EncryptedRecord] = [:]
    private var envelope: Data?
    private let fileURL: URL?

    public init(fileURL: URL? = nil) {
        self.fileURL = fileURL
        if let url = fileURL, let data = try? Data(contentsOf: url),
           let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) {
            self.records = Dictionary(uniqueKeysWithValues: snapshot.records.map { ($0.id, $0) })
            self.envelope = snapshot.envelope
        }
    }

    public func upsert(_ record: EncryptedRecord) async throws {
        records[record.id] = record
        try persist()
    }

    public func delete(id: UUID) async throws {
        records[id] = nil
        try persist()
    }

    public func fetchAll() async throws -> [EncryptedRecord] {
        Array(records.values)
    }

    public func saveEnvelope(_ data: Data) async throws {
        envelope = data
        try persist()
    }

    public func loadEnvelope() async throws -> Data? {
        envelope
    }

    /// Permanently delete all records, the key envelope, and the backing file.
    public func wipe() async {
        records.removeAll()
        envelope = nil
        if let url = fileURL { try? FileManager.default.removeItem(at: url) }
    }

    private struct Snapshot: Codable {
        var records: [EncryptedRecord]
        var envelope: Data?
    }

    private func persist() throws {
        guard let url = fileURL else { return }
        let snapshot = Snapshot(records: Array(records.values), envelope: envelope)
        try JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
    }
}
