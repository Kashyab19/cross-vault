import XCTest
@testable import VaultKit

final class VaultKitTests: XCTestCase {

    private let id = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    /// Browse item (sensitive values empty — they live in the secret).
    private func sampleItem() -> Item {
        Item(
            id: id, title: "HDFC Debit", category: .debitCard, country: .india,
            fields: [
                .init(label: "Number", value: "", sensitive: true),
                .init(label: "Name", value: "Asha R", sensitive: false),
                .init(label: "CVV", value: "", sensitive: true),
            ],
            skin: .init(network: "RuPay", bank: "HDFC", hexColor: "#0A2540"),
            createdAt: now, updatedAt: now
        )
    }

    private func sampleSecret() -> ItemSecret {
        ItemSecret(id: id, values: ["Number": "4291 7733 0011 8842", "CVV": "221"])
    }

    func testSaveStoresMetaAndSecretSeparately() async throws {
        let backend = LocalFakeBackend()
        let repo = VaultRepository(backend: backend)
        let (dek, _) = try await repo.enroll(passphrase: "calm-home-2026")
        try await repo.save(item: sampleItem(), secret: sampleSecret(), dek: dek)

        let records = try await backend.fetchAll()
        XCTAssertEqual(records.count, 1)
        XCTAssertNotNil(records[0].meta)
        XCTAssertNotNil(records[0].secret)
        XCTAssertNil(records[0].ciphertext)
    }

    func testBrowseExposesNoSensitiveValues() async throws {
        let backend = LocalFakeBackend()
        let repo = VaultRepository(backend: backend)
        let (dek, _) = try await repo.enroll(passphrase: "pass")
        try await repo.save(item: sampleItem(), secret: sampleSecret(), dek: dek)

        let items = try await repo.allItems()
        XCTAssertEqual(items.count, 1)
        let item = items[0]
        // Sensitive values must be empty in the browse model; last-4 is derived & safe.
        XCTAssertEqual(item.fields.first { $0.label == "Number" }?.value, "")
        XCTAssertEqual(item.fields.first { $0.label == "CVV" }?.value, "")
        XCTAssertEqual(item.fields.first { $0.label == "Name" }?.value, "Asha R")
        XCTAssertEqual(item.last4, "8842")
    }

    func testMetaBlobLeaksNoSecrets() async throws {
        let backend = LocalFakeBackend()
        let repo = VaultRepository(backend: backend)
        let (dek, _) = try await repo.enroll(passphrase: "pass")
        try await repo.save(item: sampleItem(), secret: sampleSecret(), dek: dek)

        // Even decrypted, the META blob must not contain full number or CVV.
        let items = try await repo.allItems()
        let metaText = String(decoding: try JSONEncoder().encode(items[0]), as: UTF8.self)
        XCTAssertFalse(metaText.contains("4291"), "full number leaked into meta")
        XCTAssertFalse(metaText.contains("221"), "CVV leaked into meta")
        XCTAssertTrue(metaText.contains("8842"), "last-4 should be present in meta")
    }

    func testRevealSecretReturnsValues() async throws {
        let backend = LocalFakeBackend()
        let repo = VaultRepository(backend: backend)
        let (dek, _) = try await repo.enroll(passphrase: "pass")
        try await repo.save(item: sampleItem(), secret: sampleSecret(), dek: dek)

        let secret = try await repo.revealSecret(id: id, dek: dek)
        XCTAssertEqual(secret.values["Number"], "4291 7733 0011 8842")
        XCTAssertEqual(secret.values["CVV"], "221")
    }

    func testWrongKeyCannotRevealSecret() async throws {
        let backend = LocalFakeBackend()
        let repo = VaultRepository(backend: backend)
        let (dek, _) = try await repo.enroll(passphrase: "pass")
        try await repo.save(item: sampleItem(), secret: sampleSecret(), dek: dek)

        let wrongDEK = RandomBytesForTest()
        do {
            _ = try await repo.revealSecret(id: id, dek: wrongDEK)
            XCTFail("a wrong DEK must not reveal secrets")
        } catch { /* expected */ }
    }

    func testLockedRepositoryRefusesBrowse() async throws {
        let backend = LocalFakeBackend()
        let repo = VaultRepository(backend: backend)
        let (dek, _) = try await repo.enroll(passphrase: "pass")
        try await repo.save(item: sampleItem(), secret: sampleSecret(), dek: dek)

        await repo.lock()
        let unlocked = await repo.isUnlocked
        XCTAssertFalse(unlocked)
        do {
            _ = try await repo.allItems()
            XCTFail("expected locked error")
        } catch {
            XCTAssertEqual(error as? VaultError, .locked)
        }
    }

    func testRecoveryKeyUnlocksAndReveals() async throws {
        let backend = LocalFakeBackend()
        let repo1 = VaultRepository(backend: backend)
        let (dek1, recoveryKey) = try await repo1.enroll(passphrase: "pass")
        try await repo1.save(item: sampleItem(), secret: sampleSecret(), dek: dek1)

        let repo2 = VaultRepository(backend: backend)
        let dek2 = try await repo2.unlock(recoveryKey: recoveryKey)
        let browsed = try await repo2.allItems()
        XCTAssertEqual(browsed, [VaultRepository.meta(from: sampleItem(), secret: sampleSecret())])
        let secret = try await repo2.revealSecret(id: id, dek: dek2)
        XCTAssertEqual(secret.values["CVV"], "221")
    }

    func testCVVIsNeverCopyable() {
        XCTAssertFalse(Item.Field(label: "CVV", value: "221", sensitive: true).isCopyable)
        XCTAssertFalse(Item.Field(label: "Security Code", value: "221", sensitive: true).isCopyable)
        XCTAssertTrue(Item.Field(label: "Number", value: "4147", sensitive: true).isCopyable)
    }

    func testDeleteRemovesItem() async throws {
        let backend = LocalFakeBackend()
        let repo = VaultRepository(backend: backend)
        let (dek, _) = try await repo.enroll(passphrase: "pass")
        try await repo.save(item: sampleItem(), secret: sampleSecret(), dek: dek)
        try await repo.delete(id: id)
        let remaining = try await repo.allItems()
        XCTAssertEqual(remaining, [])
    }
}

/// Deterministic-ish 32-byte key that differs from any real DEK.
private func RandomBytesForTest() -> Data { Data(repeating: 0xAB, count: 32) }
