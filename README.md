# Cross Vault

Encrypted iOS vault for cards, IDs & accounts across countries — your details encrypted on-device and kept behind Face ID.

A private reference vault (cards, government IDs, bank/brokerage accounts, insurance) for a
cross-border life. Everything is encrypted on-device before it's ever stored, so the backend
only ever holds ciphertext. Reference-only — it never transacts.

## Architecture

- **CryptoCore** — key hierarchy & AES-256-GCM encryption; passphrase + recovery-key double-wrapped data key (Swift package, unit-tested).
- **VaultKit** — `Item` model, `SyncBackend` seam, repository, local encrypted backend (Swift package, unit-tested).
- **App** — SwiftUI app: enrollment, biometric unlock, the wallet (Card/List/Grid), photo capture, settings.

Encryption is client-side, so any backend (currently a local file; later CloudKit/Supabase)
only sees opaque blobs — the zero-knowledge guarantee holds automatically.

## Build

The Xcode project is generated from `project.yml` via [XcodeGen](https://github.com/yonsm/XcodeGen):

```sh
brew install xcodegen
xcodegen generate
open CrossVault.xcodeproj   # then Run on a device/simulator
```

See [`docs/technical-plan.md`](docs/technical-plan.md) and [`docs/run-on-iphone.md`](docs/run-on-iphone.md).

## Security notes

- Master key derived from a passphrase (PBKDF2 baseline → Argon2id before ship), held in the Keychain behind Face ID / Touch ID.
- A user-held recovery key can restore the vault if the passphrase is forgotten; nothing can be reset by anyone else.
- Sensitive fields are masked and reveal only behind biometrics; card security codes (CVV) are never copyable.
