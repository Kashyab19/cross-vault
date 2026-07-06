import XCTest
@testable import CryptoCore

final class CryptoCoreTests: XCTestCase {

    let manager = KeyManager()
    let crypto = VaultCrypto()

    // MARK: - Subkey derivation (meta vs secret)

    func testSubkeysAreDeterministicAndDistinct() {
        let dek = RandomBytes.generate(32)
        let meta1 = SubKeys.derive(fromDEK: dek, scope: .meta)
        let meta2 = SubKeys.derive(fromDEK: dek, scope: .meta)
        let secret = SubKeys.derive(fromDEK: dek, scope: .secret)
        XCTAssertEqual(meta1, meta2, "derivation must be deterministic")
        XCTAssertEqual(meta1.count, 32)
        XCTAssertNotEqual(meta1, secret, "meta and secret keys must differ (domain separation)")
        XCTAssertNotEqual(meta1, dek)
    }

    func testMetaKeyCannotDecryptSecretBlob() throws {
        let dek = RandomBytes.generate(32)
        let metaKey = SubKeys.derive(fromDEK: dek, scope: .meta)
        let secretKey = SubKeys.derive(fromDEK: dek, scope: .secret)
        let blob = try crypto.encrypt(Data("4147 ...".utf8), dek: secretKey)
        XCTAssertThrowsError(try crypto.decrypt(blob, dek: metaKey),
                             "browse key must NOT decrypt secret data")
    }

    // MARK: - Record encryption round-trip

    func testEncryptDecryptRoundTrip() throws {
        let dek = RandomBytes.generate(32)
        let plaintext = Data("HDFC Debit •••• 4291".utf8)

        let blob = try crypto.encrypt(plaintext, dek: dek)
        XCTAssertNotEqual(blob, plaintext, "ciphertext must differ from plaintext")

        let recovered = try crypto.decrypt(blob, dek: dek)
        XCTAssertEqual(recovered, plaintext)
    }

    func testCiphertextLooksRandom() throws {
        // The cloud only ever sees this blob — it must reveal nothing about the plaintext.
        let dek = RandomBytes.generate(32)
        let plaintext = Data(String(repeating: "A", count: 256).utf8)
        let blob = try crypto.encrypt(plaintext, dek: dek)
        // No long run of a repeated byte should survive encryption.
        let repeatedA = blob.filter { $0 == 0x41 }.count
        XCTAssertLessThan(repeatedA, 16, "ciphertext should not echo plaintext structure")
    }

    func testNonceIsRandomPerEncryption() throws {
        let dek = RandomBytes.generate(32)
        let plaintext = Data("same input".utf8)
        let a = try crypto.encrypt(plaintext, dek: dek)
        let b = try crypto.encrypt(plaintext, dek: dek)
        XCTAssertNotEqual(a, b, "encrypting the same data twice must yield different blobs")
    }

    // MARK: - Tamper detection

    func testTamperedBlobFailsToDecrypt() throws {
        let dek = RandomBytes.generate(32)
        var blob = try crypto.encrypt(Data("secret".utf8), dek: dek)
        blob[blob.count / 2] ^= 0xFF // flip a byte
        XCTAssertThrowsError(try crypto.decrypt(blob, dek: dek))
    }

    func testWrongKeyFailsToDecrypt() throws {
        let blob = try crypto.encrypt(Data("secret".utf8), dek: RandomBytes.generate(32))
        XCTAssertThrowsError(try crypto.decrypt(blob, dek: RandomBytes.generate(32)))
    }

    // MARK: - Enrollment + unlock

    func testEnrollAndUnlockWithPassphrase() throws {
        let result = try manager.enroll(passphrase: "correct horse battery staple")
        let dek = try manager.unlock(passphrase: "correct horse battery staple", envelope: result.envelope)
        XCTAssertEqual(dek.count, 32)
    }

    func testWrongPassphraseFails() throws {
        let result = try manager.enroll(passphrase: "right-passphrase")
        XCTAssertThrowsError(try manager.unlock(passphrase: "wrong-passphrase", envelope: result.envelope))
    }

    func testEnvelopeContainsNoPlaintextDEK() throws {
        // Defense in depth: the persisted/synced envelope must not contain the raw DEK.
        let result = try manager.enroll(passphrase: "pass")
        let dek = try manager.unlock(passphrase: "pass", envelope: result.envelope)
        XCTAssertFalse(result.envelope.dekWrappedByPassphrase.contains(dek))
        XCTAssertFalse(result.envelope.dekWrappedByRecovery.contains(dek))
    }

    // MARK: - Recovery key path

    func testRecoveryKeyUnlocksSameDEK() throws {
        let result = try manager.enroll(passphrase: "pass")
        let viaPass = try manager.unlock(passphrase: "pass", envelope: result.envelope)
        let viaRecovery = try manager.unlock(recoveryKey: result.recoveryKey, envelope: result.envelope)
        XCTAssertEqual(viaPass, viaRecovery, "both paths must yield the identical DEK")
    }

    func testWrongRecoveryKeyFails() throws {
        let result = try manager.enroll(passphrase: "pass")
        XCTAssertThrowsError(try manager.unlock(recoveryKey: RandomBytes.generate(32), envelope: result.envelope))
    }

    // MARK: - Passphrase change without re-encrypting data

    func testChangePassphraseKeepsSameDEK() throws {
        let result = try manager.enroll(passphrase: "old-pass")
        let originalDEK = try manager.unlock(passphrase: "old-pass", envelope: result.envelope)

        // Encrypt a record under the original DEK.
        let record = Data("ICICI Credit •••• 7733".utf8)
        let blob = try crypto.encrypt(record, dek: originalDEK)

        let updated = try manager.changePassphrase(old: "old-pass", new: "new-pass", envelope: result.envelope)

        // Old passphrase no longer works; new one does and yields the SAME dek.
        XCTAssertThrowsError(try manager.unlock(passphrase: "old-pass", envelope: updated))
        let newDEK = try manager.unlock(passphrase: "new-pass", envelope: updated)
        XCTAssertEqual(newDEK, originalDEK)

        // The pre-existing record still decrypts — no data migration needed.
        XCTAssertEqual(try crypto.decrypt(blob, dek: newDEK), record)

        // Recovery key still works after passphrase change.
        XCTAssertEqual(try manager.unlock(recoveryKey: result.recoveryKey, envelope: updated), originalDEK)
    }
}
