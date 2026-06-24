import XCTest
@testable import VaultKit

final class VaultKitTests: XCTestCase {

    private func sampleItem() -> Item {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        return Item(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            title: "HDFC Debit",
            category: .debitCard,
            country: .india,
            fields: [
                .init(label: "Number", value: "4291 7733 0011 8842", sensitive: true),
                .init(label: "Expiry", value: "08/29", sensitive: false),
                .init(label: "CVV", value: "221", sensitive: true),
            ],
            skin: .init(network: "RuPay", bank: "HDFC", hexColor: "#0A2540"),
            createdAt: now, updatedAt: now
        )
    }

    func testEnrollSaveFetchRoundTrip() async throws {
        let backend = LocalFakeBackend()
        let repo = VaultRepository(backend: backend)

        _ = try await repo.enroll(passphrase: "calm-home-2026")
        try await repo.save(sampleItem())

        let items = try await repo.allItems()
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first, sampleItem())
    }

    func testBackendHoldsOnlyCiphertext() async throws {
        // Zero-knowledge: the backend must never contain plaintext field values.
        let backend = LocalFakeBackend()
        let repo = VaultRepository(backend: backend)
        _ = try await repo.enroll(passphrase: "pass")
        try await repo.save(sampleItem())

        let records = try await backend.fetchAll()
        XCTAssertEqual(records.count, 1)
        let blob = records[0].ciphertext
        let haystack = String(decoding: blob, as: UTF8.self)
        XCTAssertFalse(haystack.contains("4291"), "card number leaked into backend")
        XCTAssertFalse(haystack.contains("HDFC"), "bank name leaked into backend")
        XCTAssertFalse(haystack.contains("221"), "CVV leaked into backend")
    }

    func testLockedRepositoryRefusesReads() async throws {
        let backend = LocalFakeBackend()
        let repo = VaultRepository(backend: backend)
        _ = try await repo.enroll(passphrase: "pass")
        try await repo.save(sampleItem())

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

    func testUnlockOnFreshRepoSeesSyncedData() async throws {
        // Simulate a second device: same backend, brand-new repository instance.
        let backend = LocalFakeBackend()
        let repo1 = VaultRepository(backend: backend)
        let recoveryKey = try await repo1.enroll(passphrase: "pass")
        try await repo1.save(sampleItem())

        let repo2 = VaultRepository(backend: backend)
        try await repo2.unlock(passphrase: "pass")
        let items2 = try await repo2.allItems()
        XCTAssertEqual(items2, [sampleItem()])

        // And recovery key works on the fresh instance too.
        let repo3 = VaultRepository(backend: backend)
        try await repo3.unlock(recoveryKey: recoveryKey)
        let items3 = try await repo3.allItems()
        XCTAssertEqual(items3, [sampleItem()])
    }

    func testWrongPassphraseCannotUnlock() async throws {
        let backend = LocalFakeBackend()
        let repo = VaultRepository(backend: backend)
        _ = try await repo.enroll(passphrase: "right")

        let repo2 = VaultRepository(backend: backend)
        do {
            try await repo2.unlock(passphrase: "wrong")
            XCTFail("expected failure")
        } catch {
            // expected
        }
    }

    func testCVVIsNeverCopyable() {
        XCTAssertFalse(Item.Field(label: "CVV", value: "221", sensitive: true).isCopyable)
        XCTAssertFalse(Item.Field(label: "cvc", value: "221", sensitive: true).isCopyable)
        XCTAssertFalse(Item.Field(label: "Security Code", value: "221", sensitive: true).isCopyable)
        XCTAssertFalse(Item.Field(label: "CID", value: "1234", sensitive: true).isCopyable)
        // Normal fields stay copyable.
        XCTAssertTrue(Item.Field(label: "Number", value: "4147", sensitive: true).isCopyable)
        XCTAssertTrue(Item.Field(label: "Expiry", value: "08/29", sensitive: false).isCopyable)
    }

    func testDeleteRemovesItem() async throws {
        let backend = LocalFakeBackend()
        let repo = VaultRepository(backend: backend)
        _ = try await repo.enroll(passphrase: "pass")
        let item = sampleItem()
        try await repo.save(item)
        try await repo.delete(id: item.id)
        let remaining = try await repo.allItems()
        XCTAssertEqual(remaining, [])
    }
}
