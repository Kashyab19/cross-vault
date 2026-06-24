import Foundation

/// A single thing in the vault. Generic enough for cards, government IDs,
/// bank/brokerage accounts, insurance, memberships.
public struct Item: Codable, Identifiable, Equatable, Hashable, Sendable {
    public enum Category: String, Codable, CaseIterable, Sendable {
        case creditCard, debitCard, governmentID, bankAccount, brokerage, insurance, membership, other

        public var displayName: String {
            switch self {
            case .creditCard: return "Credit Card"
            case .debitCard: return "Debit Card"
            case .governmentID: return "Government ID"
            case .bankAccount: return "Bank Account"
            case .brokerage: return "Brokerage"
            case .insurance: return "Insurance"
            case .membership: return "Membership"
            case .other: return "Other"
            }
        }
    }

    public enum Country: String, Codable, CaseIterable, Sendable {
        case us = "US"
        case india = "IN"
        case other = "XX"
    }

    public var id: UUID
    public var title: String
    public var category: Category
    public var country: Country
    /// Ordered key/value fields (e.g. "Number" -> "4291 ...", "Expiry" -> "08/29", "CVV" -> "***").
    public var fields: [Field]
    /// Cosmetic skin hints (network/bank/color) for the Wallet UI. Non-sensitive.
    public var skin: Skin
    public var createdAt: Date
    public var updatedAt: Date
    /// Manual sort position set by drag-to-reorder. Optional so older encrypted records
    /// (saved before reordering existed) still decode; nil items fall back to recency.
    public var order: Int?
    /// Archived cards are hidden from the main wallet but kept (restorable). Optional for
    /// backward-compatible decoding of records saved before archiving existed.
    public var archived: Bool?

    public var isArchived: Bool { archived ?? false }

    /// Optional front/back reference photos (compressed JPEG bytes). Stored inside the
    /// item's encrypted blob — never plaintext. Great for IDs/insurance where the physical
    /// card carries far more than structured fields capture. Optional for backward-compatible decoding.
    public var frontImage: Data?
    public var backImage: Data?

    public var hasImages: Bool { frontImage != nil || backImage != nil }

    public init(id: UUID, title: String, category: Category, country: Country,
                fields: [Field], skin: Skin = .init(), createdAt: Date, updatedAt: Date,
                order: Int? = nil, archived: Bool? = nil,
                frontImage: Data? = nil, backImage: Data? = nil) {
        self.id = id
        self.title = title
        self.category = category
        self.country = country
        self.fields = fields
        self.skin = skin
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.order = order
        self.archived = archived
        self.frontImage = frontImage
        self.backImage = backImage
    }

    public struct Field: Codable, Equatable, Hashable, Sendable {
        public var label: String
        public var value: String
        /// Sensitive fields are masked by default and revealed only behind Face ID.
        public var sensitive: Bool
        public init(label: String, value: String, sensitive: Bool) {
            self.label = label
            self.value = value
            self.sensitive = sensitive
        }

        /// Whether this field may be copied to the clipboard. Card security codes
        /// (CVV/CVC/CID) must NEVER be copyable — the clipboard is readable by other
        /// apps and syncs via Universal Clipboard. Reveal-only, by design.
        public var isCopyable: Bool {
            let l = label.lowercased().replacingOccurrences(of: " ", with: "")
            let blocked = ["cvv", "cvc", "cvn", "cid", "securitycode"]
            return !blocked.contains { l.contains($0) }
        }
    }

    public struct Skin: Codable, Equatable, Hashable, Sendable {
        public var network: String?   // e.g. "Visa", "Mastercard", "RuPay"
        public var bank: String?      // e.g. "HDFC", "Chase"
        public var hexColor: String?  // e.g. "#0A2540"
        public init(network: String? = nil, bank: String? = nil, hexColor: String? = nil) {
            self.network = network
            self.bank = bank
            self.hexColor = hexColor
        }
    }
}
