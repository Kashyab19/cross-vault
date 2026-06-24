# CrossVault — Technical Plan

A private, iPhone-only, end-to-end-encrypted vault for cards, government IDs, bank/brokerage
accounts, and insurance across two countries (US + India). **Reference-only — never transacts.**

## Product spine (from brainstorming)
- **Job:** one calm home — a single trusted place for a cross-border financial identity.
- **Hero feeling:** total trust & security, shown ONCE (a lock ceremony on save), then invisible.
- **Daily magic:** delightful, sub-2-second retrieval and one-tap copy.
- **Audience:** me-first, door open to people like me later.

## Guiding principles
1. **Zero-knowledge:** the cloud only ever holds ciphertext. Even Apple can't read it.
2. **Security shown once, then invisible.**
3. **Retrieval is the hero.**
4. **Durability = trust:** losing the key must be near-impossible by design (recovery key).
5. **Restraint:** smallest thing that proves the security model first.

## Decisions locked
- Storage/sync: **CloudKit private DB** + our own E2E encryption layer (no backend to run).
- Platform: **iOS native, SwiftUI**.
- Recovery: **user-held recovery key** (truest to "I hold the only key"), not iCloud escrow.

## Tech stack
| Layer | Choice |
|---|---|
| UI | Swift + SwiftUI |
| Local store | SQLite (GRDB) / SwiftData — encrypted blobs only |
| Crypto | CryptoKit (AES-256-GCM); KDF: PBKDF2 baseline → **swap to Argon2id** before ship |
| Key storage | Keychain + Secure Enclave, Face ID gate |
| Sync | CloudKit private database |
| OCR (later) | Vision framework, on-device |

## Key hierarchy
```
passphrase --KDF(salt)--> MasterKey ---wrap--\
                                              >--- DEK --- encrypts every record
recoveryKey ----------------------------wrap-/
```
The DEK encrypts all records and is never stored in plaintext; it's wrapped twice so either
the passphrase or the recovery key restores it. Changing the passphrase only re-wraps the DEK.

---

## Phases

### Phase 0 — Security spike (MVP) — ✅ crypto core DONE
Prove zero-knowledge E2E + recovery. Success = CloudKit record is unreadable ciphertext.
- [x] Key hierarchy: passphrase→MasterKey→DEK, DEK double-wrapped (passphrase + recovery key)
- [x] AES-256-GCM record encryption, random nonce per record
- [x] Tamper test (GCM auth), wrong-key/wrong-passphrase fail closed
- [x] Recovery-key path unlocks same DEK
- [x] Passphrase change without re-encrypting records
- [x] Headless unit tests (11 passing) in `CryptoCore` Swift package
- [x] VaultKit layer: `Item`, `SyncBackend` seam, `VaultRepository`, `LocalFakeBackend` (6 tests)
- [x] SwiftUI app shell: enroll → recovery key → unlock → list → add → Face-ID reveal (builds + runs in sim)
- [x] Wire DEK storage into Keychain (`.biometryCurrentSet`) for one-glance Face ID unlock
- [ ] Run on physical iPhone via free personal-team signing (see `docs/run-on-iphone.md`)
- [ ] **Deferred (needs paid Apple Developer acct):** CloudKit backend + verify ciphertext in dashboard.
      Interim free option: generic encrypted backend (e.g. Supabase) conforming to `SyncBackend`.

### Phase 1 — Core vault
Generic `Item` model (type, country, category, fields, skin meta), encrypted CRUD, manual
entry, list + Face-ID reveal, masking, one-tap copy, screenshot protection.

### Phase 2 — Lock ceremony + Wallet UI
The one-time lock animation/haptic on save; stacked cards; country/category filters; card
skins; smart retrieval (recent/frequent floats up; search one tap away).

### Phase 3 — Capture
Vision OCR for card number/expiry; front/back photo storage for IDs (encrypted); review screen.

### Phase 4 — Durability & recovery UX
Recovery-key generation + reassuring UI; new-device restore; optional encrypted export.

## Cross-cutting / threat model
- Nonce never reused; random per encryption (done in core).
- Zero out decrypted secrets ASAP; no plaintext in logs/previews.
- App-open Face ID; per-reveal Face ID; auto-lock on background.
- **Before ship:** replace PBKDF2 with Argon2id (memory-hard) behind the `KeyDeriving` protocol.

## Repo layout
```
CrossVault/
  docs/technical-plan.md
  CryptoCore/            # Swift package — pure crypto, headlessly testable (Phase 0 core)
    Sources/CryptoCore/  # KeyDerivation, VaultCrypto, KeyEnvelope, CryptoError
    Tests/               # 11 passing tests
  (app target to come)   # SwiftUI app: Keychain, CloudKit, UI
```
