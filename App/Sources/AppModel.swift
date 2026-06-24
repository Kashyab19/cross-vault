import Foundation
import SwiftUI
import VaultKit

/// App-wide state + the bridge to VaultKit. Owns the repository (wired to the local
/// fake backend for now; swap to CloudKitBackend later with one line).
@MainActor
final class AppModel: ObservableObject {
    enum Phase {
        case loading
        case needsEnrollment   // first run — set a passphrase
        case locked            // enrolled, awaiting unlock
        case unlocked
    }

    @Published private(set) var phase: Phase = .loading
    @Published private(set) var items: [Item] = []          // active (non-archived), sorted
    @Published private(set) var archivedItems: [Item] = []  // archived, most-recent first
    @Published var errorMessage: String?
    /// Shown ONCE right after enrollment so the user can save it offline.
    @Published var recoveryKeyToShow: String?
    /// True when a biometric-protected key exists, so we can offer one-glance unlock.
    @Published private(set) var canUseBiometricUnlock = false
    /// Drives the one-time lock ceremony overlay right after a save.
    @Published var showLockCeremony = false

    private let repository: VaultRepository
    private let backend: LocalFakeBackend

    init() {
        let url = AppModel.backendFileURL()
        let backend = LocalFakeBackend(fileURL: url)
        self.backend = backend
        self.repository = VaultRepository(backend: backend)
    }

    // MARK: - Lifecycle

    func bootstrap() async {
        #if DEBUG
        if ProcessInfo.processInfo.environment["SEED_DEMO"] == "1" {
            await seedDemo()
            return
        }
        #endif
        let enrolled = (try? await backend.loadEnvelope()) != nil
        canUseBiometricUnlock = enrolled && KeychainKeyStore.exists()
        phase = enrolled ? .locked : .needsEnrollment
    }

    #if DEBUG
    private func seedDemo() async {
        if (try? await backend.loadEnvelope()) == nil {
            _ = try? await repository.enroll(passphrase: "demo-passphrase")
        } else {
            try? await repository.unlock(passphrase: "demo-passphrase")
        }
        recoveryKeyToShow = nil
        for s in AppModel.demoSamples() { try? await repository.save(s) }
        showLockCeremony = false
        await refresh()
        phase = .unlocked
    }
    #endif

    func enroll(passphrase: String) async {
        do {
            let recoveryKey = try await repository.enroll(passphrase: passphrase)
            recoveryKeyToShow = recoveryKey.base32CrockfordGrouped()
            await persistSessionKey()
            await refresh()
            phase = .unlocked
        } catch {
            errorMessage = "Couldn't set up your vault. Please try again."
        }
    }

    func unlock(passphrase: String) async {
        do {
            try await repository.unlock(passphrase: passphrase)
            await persistSessionKey()
            await refresh()
            phase = .unlocked
        } catch {
            errorMessage = "Incorrect passphrase."
        }
    }

    /// One-glance unlock: read the data key from the Keychain behind Face ID.
    func unlockWithBiometrics() async {
        do {
            let key = try KeychainKeyStore.load(reason: "Unlock your vault")
            await repository.unlock(dek: key)
            await refresh()
            phase = .unlocked
        } catch {
            errorMessage = "Face ID unlock failed. Enter your passphrase."
        }
    }

    func lock() {
        Task { await repository.lock() }
        items = []
        phase = .locked
    }

    /// Permanently erase everything — all cards, the key envelope, and the biometric key —
    /// and return to first-run enrollment. Irreversible.
    func eraseAllData() async {
        await backend.wipe()
        KeychainKeyStore.delete()
        await repository.lock()
        items = []
        archivedItems = []
        canUseBiometricUnlock = false
        recoveryKeyToShow = nil
        errorMessage = nil
        phase = .needsEnrollment
    }

    /// Settings toggle: enable/disable one-glance biometric unlock.
    func setBiometricUnlock(_ enabled: Bool) async {
        if enabled {
            await persistSessionKey()
        } else {
            KeychainKeyStore.delete()
            canUseBiometricUnlock = false
        }
    }

    /// Stash the unlocked data key in the Keychain behind biometrics for fast re-entry.
    private func persistSessionKey() async {
        guard let key = await repository.exportSessionKey() else { return }
        do {
            try KeychainKeyStore.save(key)
            canUseBiometricUnlock = true
        } catch {
            // Non-fatal: passphrase unlock still works; just no one-glance unlock.
            canUseBiometricUnlock = false
        }
    }

    // MARK: - Items

    func refresh() async {
        do {
            let all = try await repository.allItems()
            items = AppModel.sorted(all.filter { !$0.isArchived })
            archivedItems = all.filter { $0.isArchived }.sorted { $0.updatedAt > $1.updatedAt }
        } catch {
            items = []; archivedItems = []
        }
    }

    /// Save an edit to an existing item (e.g. color change) — no lock ceremony.
    func update(_ item: Item) async {
        do { try await repository.save(item); await refresh() }
        catch { errorMessage = "Couldn't update this item." }
    }

    func archive(_ item: Item) async {
        var it = item; it.archived = true; it.updatedAt = Date()
        do { try await repository.save(it); await refresh() }
        catch { errorMessage = "Couldn't archive this item." }
    }

    func unarchive(_ item: Item) async {
        var it = item; it.archived = false; it.updatedAt = Date()
        do { try await repository.save(it); await refresh() }
        catch { errorMessage = "Couldn't restore this item." }
    }

    /// Manual `order` first (ascending); items without an order fall back to most-recent.
    static func sorted(_ arr: [Item]) -> [Item] {
        arr.sorted { a, b in
            switch (a.order, b.order) {
            case let (x?, y?): return x < y
            case (_?, nil):    return true
            case (nil, _?):    return false
            case (nil, nil):   return a.updatedAt > b.updatedAt
            }
        }
    }

    /// Reorder from the list's Edit mode: stamp each item's `order` and persist.
    func move(fromOffsets source: IndexSet, toOffset destination: Int) async {
        var arr = items
        arr.move(fromOffsets: source, toOffset: destination)
        for i in arr.indices { arr[i].order = i }
        items = arr
        for item in arr { try? await repository.save(item) }
    }

    #if DEBUG
    static func demoSamples() -> [Item] {
        let now = Date()
        func card(_ title: String, _ cat: Item.Category, _ country: Item.Country,
                  _ fields: [Item.Field], _ skin: Item.Skin, _ order: Int) -> Item {
            Item(id: UUID(), title: title, category: cat, country: country,
                 fields: fields, skin: skin, createdAt: now, updatedAt: now, order: order)
        }
        return [
            card("Sapphire Reserve", .creditCard, .us,
                 [.init(label: "Number", value: "4147 2025 1188 6043", sensitive: true),
                  .init(label: "Expiry", value: "08/29", sensitive: false),
                  .init(label: "CVV", value: "221", sensitive: true)],
                 .init(network: "Visa", bank: "Chase", hexColor: "#1B3A6B"), 0),
            card("Platinum", .creditCard, .us,
                 [.init(label: "Number", value: "3782 822463 10005", sensitive: true),
                  .init(label: "Expiry", value: "11/27", sensitive: false),
                  .init(label: "CVV", value: "1234", sensitive: true)],
                 .init(network: "Amex", bank: "American Express", hexColor: "#2C3E50"), 1),
            card("HDFC Millennia", .debitCard, .india,
                 [.init(label: "Number", value: "6075 8800 1234 9912", sensitive: true),
                  .init(label: "Expiry", value: "03/28", sensitive: false)],
                 .init(network: "RuPay", bank: "HDFC", hexColor: "#0A6E4F"), 2),
            card("ICICI Coral", .debitCard, .india,
                 [.init(label: "Number", value: "5241 0900 7766 1188", sensitive: true),
                  .init(label: "Expiry", value: "06/26", sensitive: false)],
                 .init(network: "Mastercard", bank: "ICICI", hexColor: "#8C3A2F"), 3),
            card("PAN Card", .governmentID, .india,
                 [.init(label: "PAN", value: "ABCDE1234F", sensitive: true)],
                 .init(bank: "Income Tax Dept", hexColor: "#3A3A52"), 4),
        ]
    }
    #endif

    func save(_ item: Item) async {
        do {
            try await repository.save(item)
            await refresh()
            showLockCeremony = true
        } catch {
            errorMessage = "Couldn't save this item."
        }
    }

    func delete(_ item: Item) async {
        do {
            try await repository.delete(id: item.id)
            await refresh()
        } catch {
            errorMessage = "Couldn't delete this item."
        }
    }

    /// Face ID gate for revealing a sensitive value.
    func revealAuthorized() async -> Bool {
        await BiometricAuth.authenticate(reason: "Reveal sensitive details")
    }

    private static func backendFileURL() -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("vault.local.json")
    }
}
