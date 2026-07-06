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
        let dek: Data
        if (try? await backend.loadEnvelope()) == nil {
            guard let r = try? await repository.enroll(passphrase: "demo-passphrase") else { return }
            dek = r.dek
        } else {
            guard let d = try? await repository.unlock(passphrase: "demo-passphrase") else { return }
            dek = d
        }
        try? KeychainKeyStore.save(dek)
        recoveryKeyToShow = nil
        for (item, secret) in AppModel.demoSamples() {
            try? await repository.save(item: item, secret: secret, dek: dek)
        }
        showLockCeremony = false
        await refresh()
        phase = .unlocked
    }
    #endif

    func enroll(passphrase: String) async {
        do {
            let (dek, recoveryKey) = try await repository.enroll(passphrase: passphrase)
            try? KeychainKeyStore.save(dek)      // DEK lives in the Enclave; reveals draw from it
            canUseBiometricUnlock = KeychainKeyStore.exists()
            recoveryKeyToShow = recoveryKey.base32CrockfordGrouped()
            await refresh()
            phase = .unlocked
        } catch {
            errorMessage = "Couldn't set up your vault. Please try again."
        }
    }

    func unlock(passphrase: String) async {
        do {
            let dek = try await repository.unlock(passphrase: passphrase)
            try? KeychainKeyStore.save(dek)
            canUseBiometricUnlock = KeychainKeyStore.exists()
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
            try await repository.unlock(dek: key)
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

    /// Look up the current copy of an item by id (active or archived).
    func item(id: UUID) -> Item? {
        items.first { $0.id == id } ?? archivedItems.first { $0.id == id }
    }

    /// Payment cards a subscription can be billed to.
    var paymentCards: [Item] {
        items.filter { $0.category == .creditCard || $0.category == .debitCard }
    }

    /// Subscriptions billed to a given card, soonest renewal first (undated last, then by name).
    func subscriptions(forCard id: UUID) -> [Item] {
        items.filter { $0.category == .subscription && $0.linkedItemID == id }
            .sorted { a, b in
                switch (a.nextRenewal(), b.nextRenewal()) {
                case let (x?, y?): return x < y
                case (_?, nil):    return true
                case (nil, _?):    return false
                case (nil, nil):   return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
                }
            }
    }

    /// Browse-only edit (color, expiry) — meta key only, no biometric.
    func update(_ item: Item) async {
        do { try await repository.updateMeta(item); await refresh() }
        catch { errorMessage = "Couldn't update this item." }
    }

    func archive(_ item: Item) async {
        var it = item; it.archived = true; it.updatedAt = Date()
        do { try await repository.updateMeta(it); await refresh() }
        catch { errorMessage = "Couldn't archive this item." }
    }

    func unarchive(_ item: Item) async {
        var it = item; it.archived = false; it.updatedAt = Date()
        do { try await repository.updateMeta(it); await refresh() }
        catch { errorMessage = "Couldn't restore this item." }
    }

    /// How many active items are currently pinned (the quick-access section caps at `maxPins`).
    static let maxPins = 3
    var pinnedCount: Int { items.filter { $0.isPinned }.count }

    func pin(_ item: Item) async {
        guard !item.isPinned, pinnedCount < AppModel.maxPins else { return }
        var it = item; it.pinned = true; it.updatedAt = Date()
        do { try await repository.updateMeta(it); await refresh() }
        catch { errorMessage = "Couldn't pin this item." }
    }

    func unpin(_ item: Item) async {
        var it = item; it.pinned = false; it.updatedAt = Date()
        do { try await repository.updateMeta(it); await refresh() }
        catch { errorMessage = "Couldn't unpin this item." }
    }

    /// Add or edit an item INCLUDING its secret values — requires the biometric-released DEK.
    func saveItem(_ item: Item, secret: ItemSecret, isNew: Bool) async {
        do {
            let dek = try KeychainKeyStore.load(reason: isNew ? "Save this item" : "Save changes")
            try await repository.save(item: item, secret: secret, dek: dek)
            await refresh()
            if isNew { showLockCeremony = true }
        } catch {
            errorMessage = "Couldn't save. Please authenticate and try again."
        }
    }

    /// Just-in-time reveal of an item's secret (values + photos). Triggers biometric via Keychain.
    func revealSecret(for item: Item) async -> ItemSecret? {
        do {
            let dek = try KeychainKeyStore.load(reason: "Reveal sensitive details")
            return try await repository.revealSecret(id: item.id, dek: dek)
        } catch {
            return nil
        }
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
        for item in arr { try? await repository.updateMeta(item) }
    }

    #if DEBUG
    static func demoSamples() -> [(Item, ItemSecret)] {
        let now = Date()
        func make(_ title: String, _ cat: Item.Category, _ country: Item.Country,
                  number: String? = nil, cvv: String? = nil, idNumber: String? = nil,
                  _ skin: Item.Skin, _ order: Int, expiryDays: Int? = nil) -> (Item, ItemSecret) {
            var values: [String: String] = [:]
            var fields: [Item.Field] = []
            if let number { values["Number"] = number; fields.append(.init(label: "Number", value: "", sensitive: true)) }
            if let cvv { values["CVV"] = cvv; fields.append(.init(label: "CVV", value: "", sensitive: true)) }
            if let idNumber { values["ID Number"] = idNumber; fields.append(.init(label: "ID Number", value: "", sensitive: true)) }
            let item = Item(id: UUID(), title: title, category: cat, country: country,
                            fields: fields, skin: skin, createdAt: now, updatedAt: now, order: order,
                            expiry: expiryDays.map { now.addingTimeInterval(Double($0) * 86_400) },
                            last4: VaultRepository.last4(from: values))
            return (item, ItemSecret(id: item.id, values: values))
        }
        return [
            make("Sapphire Reserve", .creditCard, .us, number: "4147 2025 1188 6043", cvv: "221",
                 .init(network: "Visa", bank: "Chase", hexColor: "#1B3A6B"), 0, expiryDays: 1200),
            make("Platinum", .creditCard, .us, number: "3782 822463 10005", cvv: "1234",
                 .init(network: "Amex", bank: "American Express", hexColor: "#2C3E50"), 1, expiryDays: 25),
            make("HDFC Millennia", .debitCard, .india, number: "6075 8800 1234 9912",
                 .init(network: "RuPay", bank: "HDFC", hexColor: "#0A6E4F"), 2, expiryDays: -15),
            make("ICICI Coral", .debitCard, .india, number: "5241 0900 7766 1188",
                 .init(network: "Mastercard", bank: "ICICI", hexColor: "#8C3A2F"), 3, expiryDays: 400),
            make("PAN Card", .governmentID, .india, idNumber: "ABCDE1234F",
                 .init(bank: "Income Tax Dept", hexColor: "#3A3A52"), 4, expiryDays: 800),
        ]
    }
    #endif

    func delete(_ item: Item) async {
        do {
            try await repository.delete(id: item.id)
            await refresh()
        } catch {
            errorMessage = "Couldn't delete this item."
        }
    }

    private static func backendFileURL() -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("vault.local.json")
    }
}
